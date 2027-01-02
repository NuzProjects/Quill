#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import UIKit
import IDevice
import IDeviceSwift

/// How a long call is doing, shared between the thread that runs it and the screen that shows it.
final class DevActivity: @unchecked Sendable {
	/// Goes on until it's stopped, so only starting can time out.
	let isEndless: Bool
	private let lock = NSLock()
	private var _isStopped = false
	private var _isStarted = false
	private var _count = 0
	private var _total = 0
	private var _lastChange = Date()

	init(isEndless: Bool = false) { self.isEndless = isEndless }

	private func locked<T>(_ body: () -> T) -> T {
		lock.lock()
		defer { lock.unlock() }
		return body()
	}

	var isStopped: Bool { locked { _isStopped } }
	/// The device answered and data is on its way.
	var isStarted: Bool { locked { _isStarted } }
	var count: Int { locked { _count } }
	var total: Int { locked { _total } }
	var idleTime: TimeInterval { locked { Date().timeIntervalSince(_lastChange) } }

	func stop() { locked { _isStopped = true } }
	func markStarted() { locked { _isStarted = true; _lastChange = Date() } }
	func touch() { locked { _lastChange = Date() } }
	func add(_ amount: Int) { locked { _count += amount; _lastChange = Date() } }
	func setTotal(_ total: Int) { locked { _total = total } }
}

/// Resumes once, whichever comes first: the result or the timeout.
private final class OnceContinuation<T>: @unchecked Sendable {
	private let lock = NSLock()
	private var continuation: CheckedContinuation<T, Error>?

	init(_ continuation: CheckedContinuation<T, Error>) { self.continuation = continuation }

	var isDone: Bool {
		lock.lock()
		defer { lock.unlock() }
		return continuation == nil
	}

	func resume(_ result: Result<T, Error>) {
		lock.lock()
		let waiting = continuation
		continuation = nil
		lock.unlock()
		waiting?.resume(with: result)
	}
}

/// Runs Developer Tools work on the device. The idevice calls block, so each gets its own thread,
/// and a timeout so a screen never waits forever.
enum DevTunnelRunner {
	private static let _connectTimeout: Void = idevice_set_global_timeout(12)

	/// Connects, mounts the developer disk image if the work needs it, and runs the work on a new tunnel.
	///
	/// With an `activity`, `timeout` is how long it may go without progress instead of the total.
	static func perform<T>(
		needsDiskImage: Bool = false,
		timeout: TimeInterval = 20,
		activity: DevActivity? = nil,
		_ work: @escaping @Sendable (JITTunnel) throws -> T
	) async throws -> T {
		try await prepare()
		if needsDiskImage { try await DevDiskImageCoordinator.shared.ensureMounted() }
		try Task.checkCancellation()
		activity?.touch()
		do {
			return try await run(timeout: timeout, activity: activity) {
				let tunnel = try JITTunnel()
				return try withExtendedLifetime(tunnel) { try work(tunnel) }
			}
		} catch {
			// The image may be why it failed, so check it again next time.
			if needsDiskImage { await DevDiskImageCoordinator.shared.invalidate() }
			throw error
		}
	}

	static func run<T>(
		timeout: TimeInterval,
		activity: DevActivity? = nil,
		_ work: @escaping @Sendable () throws -> T
	) async throws -> T {
		_ = _connectTimeout
		return try await withCheckedThrowingContinuation { continuation in
			let once = OnceContinuation(continuation)
			_watch(once, timeout: timeout, activity: activity)
			Thread.detachNewThread { once.resume(Result { try work() }) }
		}
	}

	private static func _watch<T>(_ once: OnceContinuation<T>, timeout: TimeInterval, activity: DevActivity?) {
		let wait = activity.map { max(1, timeout - $0.idleTime) } ?? timeout
		DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + wait) {
			guard !once.isDone else { return }
			if let activity, activity.isEndless, activity.isStarted { return }
			if let activity, activity.idleTime < timeout {
				_watch(once, timeout: timeout, activity: activity)
				return
			}
			// Ends the work too, if it ever gets going again.
			activity?.stop()
			once.resume(.failure(JITError.unreachable(.localized("The device took too long to answer."))))
		}
	}

	private static func prepare() async throws {
		guard JITAvailability.isSupported else { throw JITError.unsupported }
		guard FileManager.default.fileExists(atPath: HeartbeatManager.pairingFile()) else { throw JITError.noPairingFile }
		// Say so right away instead of waiting for a VPN nobody is going to turn on.
		if !VPNConnector.isEnabled, !LoopbackVPN.isEnabled {
			let isOn = await Task.detached { VPNConnector.isVPNOn() }.value
			guard isOn else { throw JITError.unreachable(.localized("No VPN is on.")) }
		}
		try await VPNConnector.ensureConnected(timeout: 12)
	}
}

/// Mounts the developer disk image once, however many screens ask for it.
actor DevDiskImageCoordinator {
	static let shared = DevDiskImageCoordinator()
	private var activeTask: Task<Void, Error>?
	private var isMounted = false

	func invalidate() { isMounted = false }

	func ensureMounted() async throws {
		if isMounted { return }
		if let activeTask { return try await activeTask.value }

		let task = Task<Void, Error> {
			if try await DevTunnelRunner.run(timeout: 20, { try JITTunnel().isDiskImageMounted() }) { return }
			try await JITDiskImage.downloadIfNeeded()
			do {
				try await DevTunnelRunner.run(timeout: 120) { try JITTunnel().mountDiskImage() }
			} catch let error as JITError {
				switch error {
				case .unreachable, .pairingRefused, .noPairingFile:
					// Nothing wrong with the files, and a mount that timed out may still be reading them.
					throw error
				default:
					JITDiskImage.remove()
					throw JITError.diskImage(error.localizedDescription)
				}
			}
		}
		activeTask = task
		defer { activeTask = nil }
		try await task.value
		isMounted = true
	}
}

/// Asks iOS for a little more time, for work that sends Quill to the background.
@MainActor
final class DevBackgroundTime {
	private var id = UIBackgroundTaskIdentifier.invalid

	init() {
		id = UIApplication.shared.beginBackgroundTask(withName: "Quill.DeveloperTools") { [weak self] in
			self?.end()
		}
	}

	func end() {
		guard id != .invalid else { return }
		UIApplication.shared.endBackgroundTask(id)
		id = .invalid
	}
}

#endif
