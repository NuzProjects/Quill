import Foundation
import UIKit
import UserNotifications
import IDeviceSwift
#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
import IDevice
import dnssd
#endif

/// Makes the pairing file on the device itself, with no computer.
///
/// iOS 27's Settings can pair with a computer it finds on the network. Quill announces itself as
/// one, Settings connects to it over the device's own network address, and the person types the code
/// Quill shows. Older versions of iOS only pair when a computer starts it.
@MainActor
final class OnDevicePairing: ObservableObject {
	static let shared = OnDevicePairing()

	enum Phase: Equatable {
		case idle
		/// Announced, and waiting for the person to pick Quill in Settings.
		case waiting
		/// Settings is asking for this code.
		case code(String)
		case done
		case failed(String)
	}

	@Published private(set) var phase: Phase = .idle

	nonisolated static var isSupported: Bool {
		#if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
		return false
		#else
		if #available(iOS 27.0, *) { return true }
		return false
		#endif
	}

	/// Off Wi-Fi, Quill can only announce itself inside this device. Whether Settings accepts that
	/// is up to iOS, so the screen says it may not work.
	@Published private(set) var isOffNetwork = false

	func checkNetwork() {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		// The announcement doesn't change once it's out, so neither does this.
		guard !isRunning else { return }
		isOffNetwork = !PairingHost.hasLocalNetwork
		#endif
	}

	private static let _notification = "Quill.pairing"
	private static let _timeout: UInt64 = 5 * 60

	private var _task: UIBackgroundTaskIdentifier = .invalid
	private var _timer: Task<Void, Never>?

	private init() {}

	#if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
	func start() async {}
	func stop() {}
	#else
	private var _host: PairingHost?

	var isRunning: Bool { _host != nil }

	func start() async {
		guard Self.isSupported, !isRunning else { return }
		checkNetwork()
		let host = PairingHost(isOffNetwork: isOffNetwork)
		_host = host
		phase = .waiting
		// The code comes up while Settings is on screen, so a notification is the easy way to see it.
		// Without permission the code is still shown in Quill.
		_ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
		guard _host === host else { return }

		// Quill has to keep answering while the person is in Settings.
		BackgroundAudioManager.shared.start()
		_task = UIApplication.shared.beginBackgroundTask(withName: "Quill.pairing") { [weak self] in
			Task { @MainActor in self?._endTask() }
		}
		_timer = Task { [weak self] in
			try? await Task.sleep(nanoseconds: Self._timeout * 1_000_000_000)
			guard !Task.isCancelled else { return }
			guard let self else { return }
			self._finish(.failed(self.isOffNetwork
				? .localized("iOS didn't pair without Wi-Fi. Join any Wi-Fi network, even one without internet, then try again.")
				: .localized("Pairing took too long, so Quill stopped waiting. Try again when you're ready.")))
		}

		host.run { [weak self, weak host] code in
			Task { @MainActor in
				guard let self, let host, self._host === host else { return }
				self.phase = .code(code)
				self._notify(title: .localized("Quill pairing code"), body: PairingRules.spaced(code))
			}
		} completion: { [weak self, weak host] result in
			Task { @MainActor in
				guard let self, let host, self._host === host else { return }
				do {
					let paired = try result.get()
					try paired.file.write(to: URL(fileURLWithPath: HeartbeatManager.pairingFile()), options: .atomic)
					if let udid = paired.udid { AppleIDAccount.rememberPairedUDID(udid) }
					self._finish(.done)
				} catch {
					DevLog.shared.error(error, while: "Pairing on this device", category: "Device")
					self._finish(.failed(error.localizedDescription))
				}
			}
		}
	}

	/// Stops waiting, or clears the last result.
	func stop() {
		_finish(.idle)
	}

	private func _finish(_ result: Phase) {
		phase = result
		guard let host = _host else { return }
		_host = nil
		host.cancel()
		_timer?.cancel()
		_timer = nil
		// Other work may be relying on the same silent audio.
		if DownloadManager.shared.downloads.isEmpty, !SigningProgress.shared.jobs.contains(where: { $0.stage.isActive }) {
			BackgroundAudioManager.shared.stop()
		}

		UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self._notification])
		switch result {
		case .done: _notify(title: .localized("Pairing complete"), body: .localized("Go back to Quill to finish."))
		case .failed(let reason): _notify(title: .localized("Pairing failed"), body: reason)
		default: break
		}
		_endTask()
	}

	private func _notify(title: String, body: String) {
		guard UIApplication.shared.applicationState != .active else { return }
		let content = UNMutableNotificationContent()
		content.title = title
		content.body = body
		content.sound = .default
		UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self._notification, content: content, trigger: nil))
	}

	private func _endTask() {
		guard _task != .invalid else { return }
		UIApplication.shared.endBackgroundTask(_task)
		_task = .invalid
	}
	#endif
}

#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
/// One attempt: the announcement, the listening socket and the pairing itself.
private final class PairingHost: NSObject, NetServiceDelegate, @unchecked Sendable {
	struct Paired {
		let file: Data
		let udid: String?
	}

	struct Failure: LocalizedError {
		let errorDescription: String?
	}

	/// Passed through the library's C callback.
	private final class CodeHandler {
		let call: (String) -> Void
		private(set) var wasCalled = false
		init(_ call: @escaping (String) -> Void) { self.call = call }
		func callAsFunction(_ code: String) {
			wasCalled = true
			call(code)
		}
	}

	private let _lock = NSLock()
	private var _isCancelled = false
	private var _announceFailure: String?
	/// The connection being paired, so cancelling can cut it off.
	private var _client: Int32 = -1
	/// Only touched on the main thread.
	private var _service: NetService?
	/// The announcement inside this device, and the connection its address record lives on.
	private var _localService: DNSServiceRef?
	private var _localRecords: DNSServiceRef?
	private let _isOffNetwork: Bool

	init(isOffNetwork: Bool) {
		_isOffNetwork = isOffNetwork
	}

	func run(code: @escaping (String) -> Void, completion: @escaping (Result<Paired, Error>) -> Void) {
		let thread = Thread { [self] in
			let result = Result { try _pair(code: code) }
			DispatchQueue.main.async { self._withdraw() }
			completion(result)
		}
		thread.name = "Quill.OnDevicePairing"
		thread.qualityOfService = .userInitiated
		// The pairing runs in here and the library is generous with its stack.
		thread.stackSize = 4 << 20
		thread.start()
	}

	func cancel() {
		_lock.lock()
		_isCancelled = true
		// The library works on a duplicate, and shutting down reaches that one too.
		if _client >= 0 { shutdown(_client, SHUT_RDWR) }
		_lock.unlock()
	}

	// MARK: - Pairing

	private func _pair(code: @escaping (String) -> Void) throws -> Paired {
		var handle: OpaquePointer?
		var serviceID: UnsafeMutablePointer<CChar>?
		var txt: UnsafeMutablePointer<UInt8>?
		var txtLength: UInt = 0
		// No model, so the library announces a Mac: Settings only lists computers.
		try JITTunnel.check("Couldn't start pairing") {
			pairable_host_prepare("Quill", nil, false, &handle, &serviceID, &txt, &txtLength, nil)
		}
		defer { pairable_host_free(handle) }
		guard let handle, let serviceID, let txt else { throw Failure(errorDescription: .localized("Couldn't start pairing.")) }
		let name = String(cString: serviceID)
		idevice_string_free(serviceID)
		let plist = Data(bytes: txt, count: Int(txtLength))
		idevice_data_free(txt, txtLength)
		guard let record = PairingRules.txtRecord(from: plist) else {
			throw Failure(errorDescription: .localized("Couldn't start pairing."))
		}

		let (listener, port) = try _listen()
		defer { close(listener) }
		DispatchQueue.main.async { self._announce(name: name, port: port, record: record) }

		while true {
			let client = try _accept(listener)
			let handler = CodeHandler(code)
			defer {
				_lock.lock()
				_client = -1
				close(client)
				_lock.unlock()
			}
			do {
				return try _handshake(handle, client, handler)
			} catch {
				// Something that connected and left without pairing shouldn't end the wait.
				if handler.wasCalled || _cancelled { throw error }
				DevLog.shared.log(.warning, "A connection ended before pairing began: \(error.localizedDescription)", category: "Device")
			}
		}
	}

	private func _handshake(_ handle: OpaquePointer, _ client: Int32, _ handler: CodeHandler) throws -> Paired {
		var peer: UnsafeMutablePointer<RpPairingPeerDeviceC>?
		var file: OpaquePointer?
		let error = withExtendedLifetime(handler) {
			pairable_host_accept_fd(
				handle, client,
				{ code, context in
					guard let code, let context else { return }
					Unmanaged<CodeHandler>.fromOpaque(context).takeUnretainedValue()(String(cString: code))
				},
				Unmanaged.passUnretained(handler).toOpaque(),
				&peer, &file
			)
		}
		defer {
			if let peer { rppairing_peer_device_free(peer) }
			if let file { rp_pairing_file_free(file) }
		}
		if let error {
			let detail = JITTunnel.consume(error)
			throw Failure(errorDescription: String.localized("Pairing didn't finish. Check the code and try again.") + "\n\n" + detail)
		}
		guard let file else { throw Failure(errorDescription: .localized("Pairing didn't finish. Check the code and try again.")) }

		var bytes: UnsafeMutablePointer<UInt8>?
		var length: UInt = 0
		try JITTunnel.check("Couldn't save the pairing file") {
			rp_pairing_file_to_bytes(file, &bytes, &length)
		}
		guard let bytes else { throw Failure(errorDescription: .localized("Couldn't save the pairing file.")) }
		defer { idevice_data_free(bytes, length) }
		return Paired(file: Data(bytes: bytes, count: Int(length)), udid: peer?.pointee.udid.map { String(cString: $0) })
	}

	// MARK: - Socket

	private var _cancelled: Bool {
		_lock.lock()
		defer { _lock.unlock() }
		return _isCancelled
	}

	/// Listens for IPv4 and IPv6 on a free port.
	private func _listen() throws -> (socket: Int32, port: UInt16) {
		let fd = socket(AF_INET6, SOCK_STREAM, 0)
		guard fd >= 0 else { throw _socketFailure() }
		var off: Int32 = 0
		setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &off, socklen_t(MemoryLayout<Int32>.size))

		var address = sockaddr_in6()
		var length = socklen_t(MemoryLayout<sockaddr_in6>.size)
		address.sin6_len = UInt8(length)
		address.sin6_family = sa_family_t(AF_INET6)
		address.sin6_addr = in6addr_any
		let isListening = withUnsafeMutablePointer(to: &address) {
			$0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
				bind(fd, $0, length) == 0 && listen(fd, 4) == 0 && getsockname(fd, $0, &length) == 0
			}
		}
		guard isListening else {
			let failure = _socketFailure()
			close(fd)
			throw failure
		}
		return (fd, UInt16(bigEndian: address.sin6_port))
	}

	/// Waits for this device's Settings to connect.
	private func _accept(_ listener: Int32) throws -> Int32 {
		while true {
			_lock.lock()
			let isCancelled = _isCancelled
			let announceFailure = _announceFailure
			_lock.unlock()
			if isCancelled { throw CancellationError() }
			if let announceFailure { throw Failure(errorDescription: announceFailure) }

			var waiting = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
			let ready = poll(&waiting, 1, 300)
			if ready < 0, errno != EINTR { throw _socketFailure() }
			guard ready > 0 else { continue }

			var peer = sockaddr_storage()
			var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
			let (client, address) = withUnsafeMutablePointer(to: &peer) {
				$0.withMemoryRebound(to: sockaddr.self, capacity: 1) { pointer -> (Int32, String?) in
					let client = accept(listener, pointer, &length)
					return (client, client >= 0 ? Self._text(pointer, length) : nil)
				}
			}
			guard client >= 0 else { continue }
			guard let address, PairingRules.isOwnAddress(address, own: Self._addresses().map(\.address)) else {
				DevLog.shared.log(.warning, "Ignored a pairing connection from another device", category: "Device")
				close(client)
				continue
			}

			// Writing after Settings hangs up would otherwise end Quill.
			var on: Int32 = 1
			setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
			_lock.lock()
			_client = client
			if _isCancelled { shutdown(client, SHUT_RDWR) }
			_lock.unlock()
			return client
		}
	}

	private func _socketFailure() -> Failure {
		Failure(errorDescription: String.localized("Couldn't start pairing.") + "\n\n" + String(cString: strerror(errno)))
	}

	static var hasLocalNetwork: Bool {
		PairingRules.hasLocalNetwork(_addresses().map { (name: $0.interface, address: $0.address) })
	}

	private static func _addresses() -> [(interface: String, address: String)] {
		var first: UnsafeMutablePointer<ifaddrs>?
		guard getifaddrs(&first) == 0, let first else { return [] }
		defer { freeifaddrs(first) }
		return sequence(first: first, next: { $0.pointee.ifa_next }).compactMap { entry in
			guard let address = entry.pointee.ifa_addr, [AF_INET, AF_INET6].contains(Int32(address.pointee.sa_family)) else { return nil }
			guard let text = _text(address, socklen_t(address.pointee.sa_len)) else { return nil }
			return (String(cString: entry.pointee.ifa_name), text)
		}
	}

	private static func _text(_ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> String? {
		var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
		guard getnameinfo(address, length, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
		return String(cString: host)
	}

	// MARK: - Announcement

	/// The system's own Bonjour, which needs only the Local Network permission. The library can
	/// announce by itself too, but that takes an entitlement Apple hands out on request.
	private func _announce(name: String, port: UInt16, record: [String: Data]) {
		guard !_cancelled else { return }
		if _isOffNetwork {
			_announceOnDevice(name: name, port: port, record: record)
			return
		}
		let service = NetService(domain: "local.", type: PairingRules.serviceType, name: name, port: Int32(port))
		service.delegate = self
		service.setTXTRecord(NetService.data(fromTXTRecord: record))
		service.publish()
		_service = service
	}

	/// With no network to announce on, tells only this device's own apps, and points them at
	/// 127.0.0.1. Bonjour doesn't make an address for that by itself, so Quill adds one.
	private func _announceOnDevice(name: String, port: UInt16, record: [String: Data]) {
		let localOnly = UInt32.max // kDNSServiceInterfaceIndexLocalOnly, a macro Swift may not import
		let host = "quill-\(UUID().uuidString.prefix(8).lowercased()).local."
		let txt = NetService.data(fromTXTRecord: record)
		// Everything runs on the main queue, and `_withdraw` ends both there before self can go.
		let context = Unmanaged.passUnretained(self).toOpaque()

		var error = DNSServiceCreateConnection(&_localRecords)
		if error == DNSServiceErrorType(kDNSServiceErr_NoError), let records = _localRecords {
			DNSServiceSetDispatchQueue(records, .main)
			var address = inet_addr("127.0.0.1")
			var recordRef: DNSRecordRef?
			error = DNSServiceRegisterRecord(
				records, &recordRef, DNSServiceFlags(kDNSServiceFlagsUnique), localOnly, host,
				UInt16(kDNSServiceType_A), UInt16(kDNSServiceClass_IN), 4, &address, 0,
				{ _, _, _, error, context in
					guard error != DNSServiceErrorType(kDNSServiceErr_NoError), let context else { return }
					Unmanaged<PairingHost>.fromOpaque(context).takeUnretainedValue()._announceFailed("address \(error)")
				}, context
			)
		}
		if error == DNSServiceErrorType(kDNSServiceErr_NoError) {
			error = txt.withUnsafeBytes { bytes in
				DNSServiceRegister(
					&_localService, 0, localOnly, name, PairingRules.serviceType, "local.", host,
					port.bigEndian, UInt16(bytes.count), bytes.baseAddress,
					{ _, _, error, _, _, _, context in
						guard error != DNSServiceErrorType(kDNSServiceErr_NoError), let context else { return }
						Unmanaged<PairingHost>.fromOpaque(context).takeUnretainedValue()._announceFailed("service \(error)")
					}, context
				)
			}
		}
		if error == DNSServiceErrorType(kDNSServiceErr_NoError), let service = _localService {
			DNSServiceSetDispatchQueue(service, .main)
		} else {
			_announceFailed("local \(error)")
		}
	}

	private func _withdraw() {
		if let service = _localService { DNSServiceRefDeallocate(service) }
		if let records = _localRecords { DNSServiceRefDeallocate(records) }
		_localService = nil
		_localRecords = nil
		_service?.delegate = nil
		_service?.stop()
		_service = nil
	}

	func netService(_ sender: NetService, didNotPublish errorDict: [String: NSNumber]) {
		_announceFailed("\(errorDict)")
	}

	private func _announceFailed(_ detail: String) {
		DevLog.shared.log(.error, "Couldn't announce pairing: \(detail)", category: "Device")
		_lock.lock()
		_announceFailure = _isOffNetwork
			? .localized("iOS didn't pair without Wi-Fi. Join any Wi-Fi network, even one without internet, then try again.")
			: .localized("Quill couldn't show itself to Settings. Allow Local Network for Quill in the Settings app, stay on Wi-Fi, then try again.")
		_lock.unlock()
	}
}
#endif
