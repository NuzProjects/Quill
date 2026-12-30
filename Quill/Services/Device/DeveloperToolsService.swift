import Foundation
import IDeviceSwift
#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
import IDevice
#endif

/// Models shared by Developer Tools UI (all platforms, including simulator).
struct DevRSDService: Identifiable, Equatable, Sendable {
	var id: String { "\(name):\(port)" }
	let name: String
	let port: UInt16
	let usesRemoteXPC: Bool
}

struct DevConditionGroup: Identifiable, Equatable, Sendable, Codable {
	struct Profile: Identifiable, Equatable, Sendable, Codable {
		var id: String { identifier }
		let identifier: String
		let description: String
	}

	var id: String { identifier }
	let identifier: String
	let profiles: [Profile]
}

struct DevRunningProcess: Identifiable, Equatable, Sendable {
	var id: UInt32 { pid }
	let pid: UInt32
	let name: String
	let executable: String
	let isApplication: Bool
}

struct DevEnergySample: Identifiable, Equatable, Sendable {
	var id: UInt32 { pid }
	let pid: UInt32
	let total: Double
	let cpu: Double
	let gpu: Double
	let networking: Double
	let display: Double
	let location: Double
}

struct DevLaunchResult: Equatable, Sendable {
	let pid: UInt64
	let testManagerPort: UInt16?
	let note: String
}

struct DevDeviceSummary: Equatable, Sendable, Codable {
	let kernelName: String?
	let battery: [String: String]
	let gestalt: [String: String]
}

struct DevInstalledApp: Identifiable, Equatable, Sendable, Codable {
	var id: String { bundleID }
	let bundleID: String
	let name: String
	let isDebuggable: Bool
}

struct DevContainerEntry: Identifiable, Equatable, Sendable {
	var id: String { name }
	let name: String
	let isDirectory: Bool
	let size: Int64
}

/// Caches Developer Tools data in memory (and persists key sections in UserDefaults)
/// so reopening pages shows saved values immediately without re-fetching or flashing empty spinners.
@MainActor
final class DevToolsCache: ObservableObject {
	static let shared = DevToolsCache()

	private enum Keys {
		static let installedApps = "Quill.DevTools.installedApps"
		static let conditionGroups = "Quill.DevTools.conditionGroups"
		static let activeCondition = "Quill.DevTools.activeCondition"
		static let deviceSummary = "Quill.DevTools.deviceSummary"
		static let lastLatitude = "Quill.DevTools.lastLatitude"
		static let lastLongitude = "Quill.DevTools.lastLongitude"
		static let lastLocationStatus = "Quill.DevTools.lastLocationStatus"
	}

	private let defaults = UserDefaults.standard

	@Published var installedApps: [DevInstalledApp] = [] {
		didSet { _save(installedApps, key: Keys.installedApps) }
	}
	@Published var processes: [DevRunningProcess] = []
	@Published var energySamples: [UInt32: DevEnergySample] = [:]
	@Published var crashReports: [String] = []
	@Published var conditionGroups: [DevConditionGroup] = [] {
		didSet { _save(conditionGroups, key: Keys.conditionGroups) }
	}
	@Published var activeCondition: String? {
		didSet { defaults.set(activeCondition, forKey: Keys.activeCondition) }
	}
	@Published var deviceSummary: DevDeviceSummary? {
		didSet {
			if let deviceSummary {
				_save(deviceSummary, key: Keys.deviceSummary)
			}
		}
	}
	@Published var containerApps: [AppDataApp] = []
	var containerEntries: [String: [DevContainerEntry]] = [:]

	@Published var lastLatitude: String {
		didSet { defaults.set(lastLatitude, forKey: Keys.lastLatitude) }
	}
	@Published var lastLongitude: String {
		didSet { defaults.set(lastLongitude, forKey: Keys.lastLongitude) }
	}
	@Published var lastLocationStatus: String? {
		didSet { defaults.set(lastLocationStatus, forKey: Keys.lastLocationStatus) }
	}

	private init() {
		lastLatitude = defaults.string(forKey: Keys.lastLatitude) ?? "37.3346"
		lastLongitude = defaults.string(forKey: Keys.lastLongitude) ?? "-122.0090"
		lastLocationStatus = defaults.string(forKey: Keys.lastLocationStatus)
		activeCondition = defaults.string(forKey: Keys.activeCondition)
		installedApps = _load([DevInstalledApp].self, key: Keys.installedApps) ?? []
		conditionGroups = _load([DevConditionGroup].self, key: Keys.conditionGroups) ?? []
		deviceSummary = _load(DevDeviceSummary.self, key: Keys.deviceSummary)
	}

	private func _save<T: Encodable>(_ value: T, key: String) {
		if let data = try? JSONEncoder().encode(value) {
			defaults.set(data, forKey: key)
		}
	}

	private func _load<T: Decodable>(_ type: T.Type, key: String) -> T? {
		guard let data = defaults.data(forKey: key) else { return nil }
		return try? JSONDecoder().decode(type, from: data)
	}
}

/// Ensures a checked continuation is resumed exactly once even if a blocking C call finishes after timeout.
private final class _OnceContinuation<T: Sendable>: @unchecked Sendable {
	private let lock = NSLock()
	private var resumed = false
	private let continuation: CheckedContinuation<T, Error>

	init(_ continuation: CheckedContinuation<T, Error>) {
		self.continuation = continuation
	}

	func resume(_ result: Result<T, Error>) {
		lock.lock()
		guard !resumed else {
			lock.unlock()
			return
		}
		resumed = true
		lock.unlock()
		continuation.resume(with: result)
	}
}

/// Serializes Developer Disk Image checks/downloads/mounts so two views never race,
/// and caches the mounted flag so repeat actions don't open an extra tunnel round-trip.
actor DevDiskImageCoordinator {
	static let shared = DevDiskImageCoordinator()
	private var activeTask: Task<Void, Error>?
	private var isMounted = false

	func invalidate() {
		isMounted = false
	}

	func ensureMounted() async throws {
		if isMounted { return }
		if let existing = activeTask {
			return try await existing.value
		}
		let task = Task<Void, Error> {
			#if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
			throw JITError.unsupported
			#else
			if try await !DevTunnelRunner.run(timeout: 12, { try JITTunnel().isDiskImageMounted() }) {
				try await JITDiskImage.downloadIfNeeded()
				do {
					try await DevTunnelRunner.run(timeout: 60) { try JITTunnel().mountDiskImage() }
				} catch {
					JITDiskImage.remove()
					throw JITError.diskImage(error.localizedDescription)
				}
			}
			#endif
		}
		activeTask = task
		defer { activeTask = nil }
		try await task.value
		isMounted = true
	}
}

/// Thread-safe stop flag used by streaming tunnel operations (`os_trace_relay`, `pcapd`).
final class DevStreamStopFlag: @unchecked Sendable {
	private let lock = NSLock()
	private var stopped = false

	func stop() {
		lock.lock()
		stopped = true
		lock.unlock()
	}

	var isStopped: Bool {
		lock.lock()
		defer { lock.unlock() }
		return stopped
	}
}

/// Shared helper to run blocking `idevice` work on a dedicated thread with a timeout so UI never spins forever.
enum DevTunnelRunner {
	private static let _configuredTimeout: Void = {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		idevice_set_global_timeout(12)
		#endif
	}()

	/// Runs blocking tunnel work with an optional timeout (pass `nil` for long-running user-stopped streams).
	static func run<T: Sendable>(
		timeout: TimeInterval? = 15,
		_ work: @escaping @Sendable () throws -> T
	) async throws -> T {
		_ = _configuredTimeout
		return try await withCheckedThrowingContinuation { continuation in
			let gate = _OnceContinuation(continuation)
			if let timeout {
				DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
					gate.resume(.failure(JITError.unreachable("Timed out waiting for your device. Make sure your VPN is connected and Wi-Fi is on, then try again.")))
				}
			}
			Thread.detachNewThread {
				gate.resume(Result { try work() })
			}
		}
	}

	static func prepare() async throws {
		_ = _configuredTimeout
		guard JITAvailability.isSupported else { throw JITError.unsupported }
		let pairingPath = HeartbeatManager.pairingFile()
		let (hasPairing, vpnOn) = await Task.detached(priority: .userInitiated) {
			(FileManager.default.fileExists(atPath: pairingPath), VPNConnector.isVPNOn())
		}.value
		guard hasPairing else {
			throw JITError.noPairingFile
		}
		// Fast-fail if no loopback VPN is switched on and Auto-VPN isn't configured.
		if !vpnOn && !VPNConnector.isEnabled && !LoopbackVPN.isEnabled {
			throw JITError.unreachable("No VPN tunnel is active. Turn on WireGuard or LocalDevVPN first (Settings → Installation → Setup).")
		}
		try await VPNConnector.ensureConnected(timeout: 12)
	}

	static func ensureDiskImageMounted() async throws {
		try await DevDiskImageCoordinator.shared.ensureMounted()
	}

	static func invalidateDiskImage() async {
		await DevDiskImageCoordinator.shared.invalidate()
	}
}

#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
private func _withCStringArray<R>(_ strings: [String], _ body: (UnsafePointer<UnsafePointer<CChar>?>?, UInt) throws -> R) rethrows -> R {
	var allocated: [UnsafeMutablePointer<CChar>] = []
	allocated.reserveCapacity(strings.count)
	for string in strings {
		if let dup = strdup(string) {
			allocated.append(dup)
		}
	}
	defer {
		for ptr in allocated { free(ptr) }
	}
	let constPointers: [UnsafePointer<CChar>?] = allocated.map { UnsafePointer($0) }
	if constPointers.isEmpty {
		return try body(nil, 0)
	}
	return try constPointers.withUnsafeBufferPointer { buffer in
		try body(buffer.baseAddress, UInt(buffer.count))
	}
}

private func _formatPlistValue(_ value: Any) -> String {
	if let number = value as? NSNumber {
		if CFGetTypeID(number) == CFBooleanGetTypeID() {
			return number.boolValue ? String.localized("Yes") : String.localized("No")
		}
		return number.stringValue
	}
	if let string = value as? String { return string }
	if let date = value as? Date {
		return date.formatted(date: .abbreviated, time: .shortened)
	}
	if let data = value as? Data {
		return "\(data.count) bytes"
	}
	if let array = value as? [Any] {
		return array.map(_formatPlistValue).joined(separator: ", ")
	}
	return String(describing: value)
}

extension JITTunnel {
	// MARK: - Installed apps (all user apps, flagging debuggable ones)

	func developerApps() throws -> [DevInstalledApp] {
		var client: OpaquePointer?
		try Self.check("Couldn't list your apps") {
			installation_proxy_connect_rsd(adapter, handshake, &client)
		}
		defer { if let client { installation_proxy_client_free(client) } }

		var result: UnsafeMutableRawPointer?
		var count = 0
		try Self.check("Couldn't list your apps") {
			installation_proxy_get_apps(client, "User", nil, 0, &result, &count)
		}
		guard let result else { return [] }

		let plists = result.bindMemory(to: UnsafeMutableRawPointer?.self, capacity: count)
		defer {
			for index in 0..<count { if let plist = plists[index] { plist_free(plist) } }
			idevice_data_free(result.assumingMemoryBound(to: UInt8.self), UInt(count * MemoryLayout<UnsafeMutableRawPointer?>.stride))
		}

		return (0..<count).compactMap { index -> DevInstalledApp? in
			guard let plist = plists[index], let info = Self.dictionary(from: plist),
			      let bundleID = info["CFBundleIdentifier"] as? String else { return nil }
			let name = info["CFBundleDisplayName"] as? String ?? info["CFBundleName"] as? String ?? bundleID
			let debuggable = (info["Entitlements"] as? [String: Any])?["get-task-allow"] as? Bool == true
			return DevInstalledApp(bundleID: bundleID, name: name, isDebuggable: debuggable)
		}
		.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
	}

	// MARK: - RSD Services & Remote Server

	func rsdServices() throws -> [DevRSDService] {
		var array: UnsafeMutablePointer<CRsdServiceArray>?
		try Self.check("Couldn't inspect device services") {
			rsd_get_services(handshake, &array)
		}
		guard let array else { return [] }
		defer { rsd_free_services(array) }

		let count = Int(array.pointee.count)
		guard count > 0, let services = array.pointee.services else { return [] }
		return (0..<count).compactMap { index in
			let item = services[index]
			guard let namePtr = item.name else { return nil }
			return DevRSDService(
				name: String(cString: namePtr),
				port: item.port,
				usesRemoteXPC: item.uses_remote_xpc
			)
		}
		.sorted { $0.name < $1.name }
	}

	private func _remoteServer() throws -> OpaquePointer {
		var server: OpaquePointer?
		try Self.check("Couldn't connect to developer services") {
			remote_server_connect_rsd(adapter, handshake, &server)
		}
		guard let server else { throw JITError.device("Couldn't connect to developer services.") }
		return server
	}

	// MARK: - Launch with Args / Env & XCUITest Runner

	func launchApp(
		bundleID: String,
		arguments: [String],
		environment: [String],
		startSuspended: Bool = false,
		killExisting: Bool = false,
		disableMemoryLimit: Bool = false
	) throws -> UInt64 {
		let cleanID = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !cleanID.isEmpty else { throw JITError.device("Enter a bundle identifier first.") }

		let server = try _remoteServer()
		defer { remote_server_free(server) }

		var processControl: OpaquePointer?
		try Self.check("Couldn't connect to process control") {
			process_control_new(server, &processControl)
		}
		guard let processControl else { throw JITError.device("Couldn't connect to process control.") }
		defer { process_control_free(processControl) }

		var pid: UInt64 = 0
		try Self.check("Couldn't launch \(cleanID)") {
			_withCStringArray(environment) { envPtr, envCount in
				_withCStringArray(arguments) { argPtr, argCount in
					process_control_launch_app(
						processControl,
						cleanID,
						envPtr,
						envCount,
						argPtr,
						argCount,
						startSuspended,
						killExisting,
						&pid
					)
				}
			}
		}

		if disableMemoryLimit, pid != 0, let error = process_control_disable_memory_limit(processControl, pid) {
			idevice_error_free(error)
		}
		return pid
	}

	/// Discovers `testmanagerd` over the RSD tunnel and launches the XCUITest runner bundle with
	/// test runner environment variables and arguments.
	func launchXCUITestRunner(
		bundleID: String,
		arguments: [String],
		extraEnvironment: [String],
		testConfigurationPath: String?
	) throws -> DevLaunchResult {
		let services = try rsdServices()
		let testManager = services.first {
			$0.name.localizedCaseInsensitiveContains("testmanagerd")
		}

		var env = extraEnvironment
		if !env.contains(where: { $0.hasPrefix("NSUnbufferedIO=") }) {
			env.append("NSUnbufferedIO=YES")
		}
		if let config = testConfigurationPath?.trimmingCharacters(in: .whitespacesAndNewlines), !config.isEmpty {
			env.append("XCTestConfigurationFilePath=\(config)")
		}

		let pid = try launchApp(
			bundleID: bundleID,
			arguments: arguments,
			environment: env,
			startSuspended: false,
			killExisting: true,
			disableMemoryLimit: true
		)

		let note: String
		if let tm = testManager {
			note = "Launched runner (PID \(pid)). Detected \(tm.name) on RSD port \(tm.port). Full DTX XCTest control requires an idevice build with testmanagerd FFI bindings."
		} else {
			note = "Launched runner (PID \(pid)). No testmanagerd service was advertised; mount the developer disk image first."
		}
		return DevLaunchResult(pid: pid, testManagerPort: testManager?.port, note: note)
	}

	// MARK: - Live Console (os_trace_relay)

	func streamLogs(
		pid: UInt32?,
		onBatch: @escaping ([DeveloperToolsRules.LogEntry]) -> Void,
		shouldStop: @escaping () -> Bool
	) throws {
		var client: OpaquePointer?
		try Self.check("Couldn't open the device console") {
			os_trace_relay_connect_rsd(adapter, handshake, &client)
		}
		guard let client else { throw JITError.device("Couldn't open the device console.") }
		defer { os_trace_relay_free(client) }

		var receiver: OpaquePointer?
		var targetPID = pid ?? 0
		try Self.check("Couldn't start log stream") {
			if pid != nil {
				return withUnsafePointer(to: &targetPID) { ptr in
					os_trace_relay_start_trace(client, &receiver, ptr)
				}
			} else {
				return os_trace_relay_start_trace(client, &receiver, nil)
			}
		}
		guard let receiver else { throw JITError.device("Couldn't start log stream.") }
		defer { os_trace_relay_receiver_free(receiver) }

		var nextID = 1
		var buffer: [DeveloperToolsRules.LogEntry] = []
		buffer.reserveCapacity(64)
		var lastFlush = Date()

		while !shouldStop() {
			var logPtr: UnsafeMutablePointer<OsTraceLog>?
			if let error = os_trace_relay_next(receiver, &logPtr) {
				let detail = Self.consume(error)
				if !buffer.isEmpty {
					onBatch(buffer)
					buffer.removeAll(keepingCapacity: true)
				}
				if nextID == 1 && !shouldStop() {
					throw JITError.device("Log stream ended early: \(detail)")
				}
				break
			}
			guard let logPtr else { continue }
			defer { os_trace_relay_free_log(logPtr) }

			let log = logPtr.pointee
			let message = log.message.map { String(cString: $0) } ?? ""
			let imageName = log.image_name.map { URL(fileURLWithPath: String(cString: $0)).lastPathComponent } ?? ""
			let filename = log.filename.map { URL(fileURLWithPath: String(cString: $0)).lastPathComponent } ?? ""
			let subsystem = log.label?.pointee.subsystem.map { String(cString: $0) }
			let timestamp: Date
			if log.timestamp > 0 {
				timestamp = Date(timeIntervalSince1970: TimeInterval(log.timestamp))
			} else {
				timestamp = Date()
			}
			let entry = DeveloperToolsRules.LogEntry(
				id: nextID,
				timestamp: timestamp,
				pid: log.pid,
				level: DeveloperToolsRules.levelName(log.level),
				process: filename.isEmpty ? imageName : filename,
				subsystem: subsystem,
				message: message
			)
			nextID += 1
			buffer.append(entry)

			let now = Date()
			if buffer.count >= 40 || now.timeIntervalSince(lastFlush) >= 0.15 {
				onBatch(buffer)
				buffer.removeAll(keepingCapacity: true)
				lastFlush = now
			}
		}

		if !buffer.isEmpty {
			onBatch(buffer)
		}
	}

	// MARK: - Crash Reports

	func listCrashReports(directory: String? = nil) throws -> [String] {
		var client: OpaquePointer?
		try Self.check("Couldn't open crash reports") {
			crash_report_client_connect_rsd(adapter, handshake, &client)
		}
		guard let client else { throw JITError.device("Couldn't open crash reports.") }
		defer { crash_report_client_free(client) }

		var entries: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
		var count = 0
		try Self.check("Couldn't list crash reports") {
			crash_report_client_ls(client, directory, &entries, &count)
		}
		guard let entries else { return [] }
		defer {
			for index in 0..<count {
				if let entry = entries[index] { idevice_string_free(entry) }
			}
			idevice_outer_slice_free(UnsafeMutableRawPointer(entries), UInt(count + 1))
		}
		return (0..<count)
			.compactMap { entries[$0].map { String(cString: $0) } }
			.filter { $0 != "." && $0 != ".." }
			.sorted()
	}

	func pullCrashReport(name: String) throws -> Data {
		var client: OpaquePointer?
		try Self.check("Couldn't open crash reports") {
			crash_report_client_connect_rsd(adapter, handshake, &client)
		}
		guard let client else { throw JITError.device("Couldn't open crash reports.") }
		defer { crash_report_client_free(client) }

		var bytes: UnsafeMutablePointer<UInt8>?
		var length = 0
		try Self.check("Couldn't download \(name)") {
			crash_report_client_pull(client, name, &bytes, &length)
		}
		guard let bytes, length > 0 else { return Data() }
		defer { idevice_data_free(bytes, UInt(length)) }
		return Data(bytes: bytes, count: length)
	}

	func removeCrashReport(name: String) throws {
		var client: OpaquePointer?
		try Self.check("Couldn't open crash reports") {
			crash_report_client_connect_rsd(adapter, handshake, &client)
		}
		guard let client else { throw JITError.device("Couldn't open crash reports.") }
		defer { crash_report_client_free(client) }

		try Self.check("Couldn't delete \(name)") {
			crash_report_client_remove(client, name)
		}
	}

	// MARK: - Location Simulation

	func setSimulatedLocation(latitude: Double, longitude: Double) throws {
		guard (-90...90).contains(latitude), (-180...180).contains(longitude) else {
			throw JITError.device("Latitude must be between -90 and 90, and longitude between -180 and 180.")
		}
		let server = try _remoteServer()
		defer { remote_server_free(server) }

		var sim: OpaquePointer?
		try Self.check("Couldn't open location simulation") {
			location_simulation_new(server, &sim)
		}
		guard let sim else { throw JITError.device("Couldn't open location simulation.") }
		defer { location_simulation_free(sim) }

		try Self.check("Couldn't set location") {
			location_simulation_set(sim, latitude, longitude)
		}
	}

	func clearSimulatedLocation() throws {
		let server = try _remoteServer()
		defer { remote_server_free(server) }

		var sim: OpaquePointer?
		try Self.check("Couldn't open location simulation") {
			location_simulation_new(server, &sim)
		}
		guard let sim else { throw JITError.device("Couldn't open location simulation.") }
		defer { location_simulation_free(sim) }

		try Self.check("Couldn't clear location") {
			location_simulation_clear(sim)
		}
	}

	// MARK: - Condition Inducer

	func availableConditions() throws -> [DevConditionGroup] {
		let server = try _remoteServer()
		defer { remote_server_free(server) }

		var inducer: OpaquePointer?
		try Self.check("Couldn't open condition inducer") {
			condition_inducer_new(server, &inducer)
		}
		guard let inducer else { throw JITError.device("Couldn't open condition inducer.") }
		defer { condition_inducer_free(inducer) }

		var groupsPtr: UnsafeMutablePointer<UnsafeMutablePointer<IdeviceConditionGroup>?>?
		var count: UInt = 0
		try Self.check("Couldn't load device conditions") {
			condition_inducer_available_conditions(inducer, &groupsPtr, &count)
		}
		guard let groupsPtr else { return [] }
		defer { condition_inducer_groups_free(groupsPtr, count) }

		return (0..<Int(count)).compactMap { idx -> DevConditionGroup? in
			guard let gp = groupsPtr[idx] else { return nil }
			let group = gp.pointee
			let groupID = group.identifier.map { String(cString: $0) } ?? ""
			var profiles: [DevConditionGroup.Profile] = []
			if let pPtr = group.profiles {
				for pIdx in 0..<Int(group.profiles_count) {
					let p = pPtr[pIdx]
					let pid = p.identifier.map { String(cString: $0) } ?? ""
					let desc = p.description.map { String(cString: $0) } ?? pid
					profiles.append(.init(identifier: pid, description: desc))
				}
			}
			return DevConditionGroup(identifier: groupID, profiles: profiles)
		}
	}

	func enableCondition(groupIdentifier: String, profileIdentifier: String) throws {
		let server = try _remoteServer()
		defer { remote_server_free(server) }

		var inducer: OpaquePointer?
		try Self.check("Couldn't open condition inducer") {
			condition_inducer_new(server, &inducer)
		}
		guard let inducer else { throw JITError.device("Couldn't open condition inducer.") }
		defer { condition_inducer_free(inducer) }

		try Self.check("Couldn't enable condition") {
			condition_inducer_enable(inducer, groupIdentifier, profileIdentifier)
		}
	}

	func disableCondition() throws {
		let server = try _remoteServer()
		defer { remote_server_free(server) }

		var inducer: OpaquePointer?
		try Self.check("Couldn't open condition inducer") {
			condition_inducer_new(server, &inducer)
		}
		guard let inducer else { throw JITError.device("Couldn't open condition inducer.") }
		defer { condition_inducer_free(inducer) }

		try Self.check("Couldn't disable condition") {
			condition_inducer_disable(inducer)
		}
	}

	// MARK: - Processes, Signals & Energy Monitor

	func runningProcesses() throws -> [DevRunningProcess] {
		let server = try _remoteServer()
		defer { remote_server_free(server) }

		var info: OpaquePointer?
		try Self.check("Couldn't open device info") {
			device_info_new(server, &info)
		}
		guard let info else { throw JITError.device("Couldn't open device info.") }
		defer { device_info_free(info) }

		var listPtr: UnsafeMutablePointer<UnsafeMutablePointer<IdeviceRunningProcess>?>?
		var count: UInt = 0
		try Self.check("Couldn't list running processes") {
			device_info_running_processes(info, &listPtr, &count)
		}
		guard let listPtr else { return [] }
		defer { device_info_running_processes_free(listPtr, count) }

		return (0..<Int(count)).compactMap { idx -> DevRunningProcess? in
			guard let p = listPtr[idx] else { return nil }
			let proc = p.pointee
			let name = proc.name.map { String(cString: $0) } ?? "pid \(proc.pid)"
			let real = proc.real_app_name.map { String(cString: $0) } ?? name
			return DevRunningProcess(pid: proc.pid, name: name, executable: real, isApplication: proc.is_application)
		}
		.sorted {
			if $0.isApplication != $1.isApplication { return $0.isApplication }
			return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
		}
	}

	func sendSignal(_ signal: Int32, to pid: UInt32) throws {
		var appService: OpaquePointer?
		try Self.check("Couldn't connect to app service") {
			app_service_connect_rsd(adapter, handshake, &appService)
		}
		guard let appService else { throw JITError.device("Couldn't connect to app service.") }
		defer { app_service_free(appService) }

		var response: UnsafeMutablePointer<SignalResponseC>?
		try Self.check("Couldn't send signal \(signal) to PID \(pid)") {
			app_service_send_signal(appService, pid, UInt32(signal), &response)
		}
		if let response { app_service_free_signal_response(response) }
	}

	func sampleEnergy(pids: [UInt32], duration: TimeInterval = 2.0) throws -> [DevEnergySample] {
		guard !pids.isEmpty else { return [] }
		let server = try _remoteServer()
		defer { remote_server_free(server) }

		var monitor: OpaquePointer?
		try Self.check("Couldn't open energy monitor") {
			energy_monitor_new(server, &monitor)
		}
		guard let monitor else { throw JITError.device("Couldn't open energy monitor.") }
		defer { energy_monitor_free(monitor) }

		try Self.check("Couldn't start energy sampling") {
			pids.withUnsafeBufferPointer { buf in
				energy_monitor_start_sampling(monitor, buf.baseAddress, UInt(buf.count))
			}
		}
		defer {
			pids.withUnsafeBufferPointer { buf in
				if let err = energy_monitor_stop_sampling(monitor, buf.baseAddress, UInt(buf.count)) {
					idevice_error_free(err)
				}
			}
		}

		Thread.sleep(forTimeInterval: max(0.5, duration))

		var samplesPtr: UnsafeMutablePointer<IdeviceEnergySample>?
		var count: UInt = 0
		try Self.check("Couldn't read energy samples") {
			pids.withUnsafeBufferPointer { buf in
				energy_monitor_sample_attributes(monitor, buf.baseAddress, UInt(buf.count), &samplesPtr, &count)
			}
		}
		guard let samplesPtr else { return [] }
		defer { energy_monitor_samples_free(samplesPtr, count) }

		return (0..<Int(count)).map { idx in
			let s = samplesPtr[idx]
			return DevEnergySample(
				pid: s.pid,
				total: s.total_energy,
				cpu: s.cpu_energy,
				gpu: s.gpu_energy,
				networking: s.networking_energy,
				display: s.display_energy,
				location: s.location_energy
			)
		}
	}

	// MARK: - Packet Capture (pcapd)

	func capturePackets(to url: URL, maxPackets: Int = 500, shouldStop: @escaping () -> Bool) throws -> Int {
		var client: OpaquePointer?
		try Self.check("Couldn't start packet capture") {
			pcapd_connect_rsd(adapter, handshake, &client)
		}
		guard let client else { throw JITError.device("Couldn't start packet capture.") }
		defer { pcapd_client_free(client) }

		guard FileManager.default.createFile(atPath: url.path, contents: DeveloperToolsRules.pcapGlobalHeader()) else {
			throw JITError.device("Couldn't create capture file.")
		}
		let handle = try FileHandle(forWritingTo: url)
		defer { try? handle.close() }
		try handle.seekToEnd()

		var count = 0
		while count < maxPackets && !shouldStop() {
			var packetPtr: UnsafeMutablePointer<DevicePacketHandle>?
			if let error = pcapd_next_packet(client, &packetPtr) {
				let detail = Self.consume(error)
				if count == 0 && !shouldStop() {
					try? FileManager.default.removeItem(at: url)
					throw JITError.device("Packet capture failed: \(detail)")
				}
				break
			}
			guard let packetPtr else { continue }
			defer { pcapd_device_packet_free(packetPtr) }

			let pkt = packetPtr.pointee
			guard let dataPtr = pkt.data, pkt.data_len > 0 else { continue }
			let pre = Int(pkt.frame_pre_length)
			let post = Int(pkt.frame_post_length)
			let total = Int(pkt.data_len)
			let payloadLen = max(0, total - pre - post)
			guard payloadLen > 0, pre >= 0, pre + payloadLen <= total else { continue }
			let payload = Data(bytes: dataPtr.advanced(by: pre), count: payloadLen)
			try handle.write(contentsOf: DeveloperToolsRules.pcapPacketRecord(seconds: pkt.seconds, microseconds: pkt.microseconds, payload: payload))
			count += 1
		}
		return count
	}

	// MARK: - Diagnostics, AMFI & Screenshot

	func deviceSummary() throws -> DevDeviceSummary {
		var kernelName: String?
		if let server = try? _remoteServer() {
			defer { remote_server_free(server) }
			var info: OpaquePointer?
			if device_info_new(server, &info) == nil, let info {
				defer { device_info_free(info) }
				var cName: UnsafeMutablePointer<CChar>?
				if device_info_mach_kernel_name(info, &cName) == nil, let cName {
					kernelName = String(cString: cName)
					idevice_string_free(cName)
				}
			}
		}

		var battery: [String: String] = [:]
		var gestalt: [String: String] = [:]
		var diag: OpaquePointer?
		try Self.check("Couldn't connect to diagnostics") {
			diagnostics_relay_client_connect_rsd(adapter, handshake, &diag)
		}
		if let diag {
			defer { diagnostics_relay_client_free(diag) }
			var batteryPlist: plist_t?
			if diagnostics_relay_client_gasguage(diag, &batteryPlist) == nil, let batteryPlist {
				defer { plist_free(batteryPlist) }
				if let dict = Self.dictionary(from: batteryPlist) {
					for (k, v) in dict where !(v is [String: Any]) {
						battery[k] = _formatPlistValue(v)
					}
				}
			}
			let keys = ["ProductType", "ProductVersion", "BuildVersion", "HWModelStr", "DeviceClass", "ChipID", "DieId", "CPUArchitecture", "TotalDiskCapacity"]
			var gestaltPlist: plist_t?
			let res = _withCStringArray(keys) { ptr, count in
				diagnostics_relay_client_mobilegestalt(diag, ptr, count, &gestaltPlist)
			}
			if res == nil, let gestaltPlist {
				defer { plist_free(gestaltPlist) }
				if let dict = Self.dictionary(from: gestaltPlist) {
					for (k, v) in dict where !(v is [String: Any]) {
						gestalt[k] = _formatPlistValue(v)
					}
				}
			} else if let res {
				idevice_error_free(res)
			}
		}
		return DevDeviceSummary(kernelName: kernelName, battery: battery, gestalt: gestalt)
	}

	func restartDevice() throws {
		var diag: OpaquePointer?
		try Self.check("Couldn't connect to diagnostics") {
			diagnostics_relay_client_connect_rsd(adapter, handshake, &diag)
		}
		guard let diag else { throw JITError.device("Couldn't connect to diagnostics.") }
		defer { diagnostics_relay_client_free(diag) }
		try Self.check("Couldn't restart device") { diagnostics_relay_client_restart(diag) }
	}

	func revealDeveloperMode() throws {
		var amfi: OpaquePointer?
		try Self.check("Couldn't connect to AMFI") {
			amfi_connect_rsd(adapter, handshake, &amfi)
		}
		guard let amfi else { throw JITError.device("Couldn't connect to AMFI.") }
		defer { amfi_client_free(amfi) }
		try Self.check("Couldn't reveal Developer Mode") { amfi_reveal_developer_mode_option_in_ui(amfi) }
	}

	func enableDeveloperMode() throws {
		var amfi: OpaquePointer?
		try Self.check("Couldn't connect to AMFI") {
			amfi_connect_rsd(adapter, handshake, &amfi)
		}
		guard let amfi else { throw JITError.device("Couldn't connect to AMFI.") }
		defer { amfi_client_free(amfi) }
		try Self.check("Couldn't enable Developer Mode") { amfi_enable_developer_mode(amfi) }
	}

	func takeScreenshot() throws -> Data {
		var client: OpaquePointer?
		try Self.check("Couldn't open screenshot service") {
			screenshotr_connect_rsd(adapter, handshake, &client)
		}
		guard let client else { throw JITError.device("Couldn't open screenshot service.") }
		defer { screenshotr_client_free(client) }

		var shot = ScreenshotData(data: nil, length: 0)
		try Self.check("Couldn't take screenshot") {
			screenshotr_take_screenshot(client, &shot)
		}
		defer { screenshotr_screenshot_free(shot) }
		guard let data = shot.data, shot.length > 0 else { return Data() }
		return Data(bytes: data, count: Int(shot.length))
	}

	func captureSysdiagnose(to directory: URL) throws -> URL {
		var service: OpaquePointer?
		try Self.check("Couldn't connect to diagnostics service") {
			diagnostics_service_connect_rsd(adapter, handshake, &service)
		}
		guard let service else { throw JITError.device("Couldn't connect to diagnostics service.") }
		defer { diagnostics_service_free(service) }

		var preferredName: UnsafeMutablePointer<CChar>?
		var expectedLen: UInt = 0
		var stream: OpaquePointer?
		try Self.check("Couldn't start sysdiagnose") {
			diagnostics_service_capture_sysdiagnose(service, false, &preferredName, &expectedLen, &stream)
		}
		defer {
			if let preferredName { idevice_string_free(preferredName) }
			if let stream { sysdiagnose_stream_free(stream) }
		}
		guard let stream else { throw JITError.device("Sysdiagnose returned no data stream.") }

		let filename = preferredName.map { String(cString: $0) } ?? "sysdiagnose.tar.gz"
		let dest = directory.appendingPathComponent(filename)
		guard FileManager.default.createFile(atPath: dest.path, contents: nil) else {
			throw JITError.device("Couldn't create sysdiagnose output file.")
		}
		let output = try FileHandle(forWritingTo: dest)
		defer { try? output.close() }

		var totalBytes = 0
		while true {
			var chunk: UnsafeMutablePointer<UInt8>?
			var chunkLen: UInt = 0
			if let error = sysdiagnose_stream_next(stream, &chunk, &chunkLen) {
				let detail = Self.consume(error)
				if totalBytes == 0 {
					try? FileManager.default.removeItem(at: dest)
					throw JITError.device("Sysdiagnose failed: \(detail)")
				}
				break
			}
			guard let chunk, chunkLen > 0 else { break }
			defer { idevice_data_free(chunk, chunkLen) }
			try output.write(contentsOf: Data(bytes: chunk, count: Int(chunkLen)))
			totalBytes += Int(chunkLen)
		}
		return dest
	}
}
#endif
