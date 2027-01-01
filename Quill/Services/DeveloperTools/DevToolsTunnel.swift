#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import Foundation
import IDevice
import IDeviceSwift

/// What Developer Tools asks of the device. Every call blocks, so go through `DevTunnelRunner.perform`.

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

extension JITTunnel {
	// MARK: - Apps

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

		let server = try remoteServer()
		defer { remote_server_free(server) }

		var processControl: OpaquePointer?
		try Self.check("Couldn't connect to process control") {
			process_control_new(server, &processControl)
		}
		guard let processControl else { throw JITError.device("Couldn't connect to process control.") }
		defer { process_control_free(processControl) }

		var environment = environment
		let isTestRunner = cleanID.hasSuffix(".xctrunner")
		if isTestRunner, !environment.contains(where: { $0.hasPrefix("NSUnbufferedIO=") }) {
			environment.append("NSUnbufferedIO=YES")
		}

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

		if disableMemoryLimit || isTestRunner, pid != 0, let error = process_control_disable_memory_limit(processControl, pid) {
			idevice_error_free(error)
		}
		return pid
	}

	/// The connection that the Instruments services below share.
	func remoteServer() throws -> OpaquePointer {
		var server: OpaquePointer?
		try Self.check("Couldn't connect to developer services") {
			remote_server_connect_rsd(adapter, handshake, &server)
		}
		guard let server else { throw JITError.device("Couldn't connect to developer services.") }
		return server
	}

	// MARK: - Live Console (os_trace_relay)

	/// Runs until the activity is stopped or the connection drops. Stopping takes effect with the
	/// next line the device logs.
	func streamLogs(into console: ConsoleBuffer, activity: DevActivity) throws {
		var client: OpaquePointer?
		try Self.check("Couldn't open the device console") {
			os_trace_relay_connect_rsd(adapter, handshake, &client)
		}
		guard let client else { throw JITError.device("Couldn't open the device console.") }
		defer { os_trace_relay_free(client) }

		var receiver: OpaquePointer?
		try Self.check("Couldn't open the device console") {
			os_trace_relay_start_trace(client, &receiver, nil)
		}
		guard let receiver else { throw JITError.device("Couldn't open the device console.") }
		defer { os_trace_relay_receiver_free(receiver) }
		activity.markStarted()

		var id = 0
		while !activity.isStopped {
			var line: UnsafeMutablePointer<OsTraceLog>?
			if let error = os_trace_relay_next(receiver, &line) {
				let detail = Self.consume(error)
				if activity.isStopped { return }
				throw JITError.device("The console disconnected: \(detail)")
			}
			guard let line else { continue }
			defer { os_trace_relay_free_log(line) }
			guard !activity.isStopped else { return }

			let log = line.pointee
			func name(_ path: UnsafePointer<CChar>?) -> String {
				path.map { (String(cString: $0) as NSString).lastPathComponent } ?? ""
			}
			let process = name(log.filename)
			id += 1
			console.append(.init(
				id: id,
				timestamp: log.timestamp > 0 ? Date(timeIntervalSince1970: TimeInterval(log.timestamp)) : Date(),
				pid: log.pid,
				level: DeveloperToolsRules.levelName(log.level),
				process: process.isEmpty ? name(log.image_name) : process,
				subsystem: log.label?.pointee.subsystem.map { String(cString: $0) },
				message: log.message.map { String(cString: $0) } ?? ""
			))
		}
	}

	// MARK: - Files

	/// The device's crash reports, as files. The tunnel has to outlive it.
	func crashReportFiles() throws -> AppFiles {
		var client: OpaquePointer?
		try Self.check("Couldn't open crash reports") {
			crash_report_client_connect_rsd(adapter, handshake, &client)
		}
		guard let client else { throw JITError.device("Couldn't open crash reports.") }

		// Converting takes ownership of the client, whether it works or not.
		var files: OpaquePointer?
		try Self.check("Couldn't open crash reports") {
			crash_report_client_to_afc(client, &files)
		}
		guard let files else { throw JITError.device("Couldn't open crash reports.") }
		return AppFiles(client: files)
	}

	func files(of source: DevFileSource) throws -> AppFiles {
		switch source {
		case .app(let app): return try appFiles(of: app.bundleID, access: app.access)
		case .crashReports: return try crashReportFiles()
		}
	}

	func listFolder(_ path: String, of source: DevFileSource, activity: DevActivity) throws -> [DevFile] {
		let files = try self.files(of: source)
		var result: [DevFile] = []
		var failuresInARow = 0
		for name in try files.list(path) {
			activity.touch()
			if activity.isStopped { break }
			do {
				let entry = try files.info(path.isEmpty ? name : path + "/" + name)
				result.append(DevFile(name: name, isFolder: entry.isDirectory, size: entry.size, modified: entry.modified))
				failuresInARow = 0
			} catch {
				// Some files can't be read. A dropped connection fails all of them.
				failuresInARow += 1
				if failuresInARow >= 5 { throw error }
				result.append(DevFile(name: name, isFolder: false, size: 0, modified: 0))
			}
		}
		return result
	}

	// MARK: - Conditions

	/// Conditions the device can simulate, such as a slow network. `DevSimulator` turns them on.
	func availableConditions() throws -> [DevConditionGroup] {
		let server = try remoteServer()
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

	// MARK: - Processes

	func runningProcesses() throws -> [DevRunningProcess] {
		let server = try remoteServer()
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

	func sendSignal(_ signal: Int32, to process: DevRunningProcess) throws {
		// iOS reuses process IDs, and the list on screen may be minutes old.
		guard try runningProcesses().contains(where: { $0.pid == process.pid && $0.name == process.name }) else {
			throw JITError.device("\(process.name) isn't running anymore.")
		}
		let pid = process.pid

		var appService: OpaquePointer?
		try Self.check("Couldn't connect to app service") {
			app_service_connect_rsd(adapter, handshake, &appService)
		}
		guard let appService else { throw JITError.device("Couldn't connect to app service.") }
		defer { app_service_free(appService) }

		var response: UnsafeMutablePointer<SignalResponseC>?
		try Self.check("Couldn't close \(process.name)") {
			app_service_send_signal(appService, pid, UInt32(signal), &response)
		}
		if let response { app_service_free_signal_response(response) }
	}

	func sampleEnergy(pids: [UInt32], duration: TimeInterval = 2.0) throws -> [DevEnergySample] {
		guard !pids.isEmpty else { return [] }
		let server = try remoteServer()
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

	/// Writes packets to `url` until there are `limit` of them, the activity is stopped, or the
	/// connection drops. `activity.count` is how many were saved.
	func capturePackets(to url: URL, limit: Int, activity: DevActivity) throws {
		var client: OpaquePointer?
		try Self.check("Couldn't start capturing") {
			pcapd_connect_rsd(adapter, handshake, &client)
		}
		guard let client else { throw JITError.device("Couldn't start capturing.") }
		defer { pcapd_client_free(client) }

		guard FileManager.default.createFile(atPath: url.path, contents: DeveloperToolsRules.pcapGlobalHeader()) else {
			throw JITError.device("Couldn't create the capture file.")
		}
		let output = try FileHandle(forWritingTo: url)
		defer { try? output.close() }
		try output.seekToEnd()
		activity.markStarted()

		while activity.count < limit, !activity.isStopped {
			var packet: UnsafeMutablePointer<DevicePacketHandle>?
			if let error = pcapd_next_packet(client, &packet) {
				let detail = Self.consume(error)
				// What was saved before the connection dropped is still worth keeping.
				if activity.isStopped || activity.count > 0 { return }
				throw JITError.device("Couldn't capture packets: \(detail)")
			}
			guard let packet else { continue }
			defer { pcapd_device_packet_free(packet) }

			// The file may have been handed over already if Stop came while this was waiting.
			guard !activity.isStopped else { return }
			guard let bytes = packet.pointee.data, packet.pointee.data_len > 0 else { continue }
			let frame = DeveloperToolsRules.fixedEthernetFrame(Data(bytes: bytes, count: Int(packet.pointee.data_len)))
			try output.write(contentsOf: DeveloperToolsRules.pcapPacketRecord(
				seconds: packet.pointee.seconds, microseconds: packet.pointee.microseconds, payload: frame
			))
			activity.add(1)
		}
	}

	// MARK: - Device

	func deviceInfo() throws -> DevDeviceInfo {
		var info = DevDeviceInfo()

		var lockdown: OpaquePointer?
		try Self.check("Couldn't read the device's details") {
			lockdownd_connect_rsd(adapter, handshake, &lockdown)
		}
		if let lockdown {
			defer { lockdownd_client_free(lockdown) }
			func value(_ key: String) -> String? {
				var plist: plist_t?
				if let error = lockdownd_get_value(lockdown, key, nil, &plist) {
					idevice_error_free(error)
					return nil
				}
				guard let plist else { return nil }
				defer { plist_free(plist) }
				return Self.propertyList(from: plist) as? String
			}
			info.model = value("ProductType")
			info.version = value("ProductVersion")
			info.build = value("BuildVersion")
			info.hardware = value("HardwareModel")
			info.architecture = value("CPUArchitecture")
		}

		// The battery is a bonus: show the rest if it can't be read.
		var diagnostics: OpaquePointer?
		if let error = diagnostics_relay_client_connect_rsd(adapter, handshake, &diagnostics) {
			idevice_error_free(error)
		}
		if let diagnostics {
			defer { diagnostics_relay_client_free(diagnostics) }
			var plist: plist_t?
			if let error = diagnostics_relay_client_ioregistry(diagnostics, nil, nil, "IOPMPowerSource", &plist) {
				idevice_error_free(error)
			}
			if let plist {
				defer { plist_free(plist) }
				if let entry = Self.dictionary(from: plist) {
					info.battery = DeveloperToolsRules.battery(from: entry)
				}
			}
		}
		return info
	}

	private static func propertyList(from plist: plist_t) -> Any? {
		var xml: UnsafeMutablePointer<CChar>?
		var length: UInt32 = 0
		plist_to_xml(plist, &xml, &length)
		guard let xml else { return nil }
		defer { plist_mem_free(xml) }
		return try? PropertyListSerialization.propertyList(from: Data(bytes: xml, count: Int(length)), format: nil)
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

	/// The Instruments screenshot service. The older `screenshotr` is gone since iOS 17.
	func takeScreenshot() throws -> Data {
		let server = try remoteServer()
		defer { remote_server_free(server) }

		var client: OpaquePointer?
		try Self.check("Couldn't take a screenshot") {
			screenshot_client_new(server, &client)
		}
		guard let client else { throw JITError.device("Couldn't take a screenshot.") }
		defer { screenshot_client_free(client) }

		var bytes: UnsafeMutablePointer<UInt8>?
		var length: UInt = 0
		try Self.check("Couldn't take a screenshot") {
			screenshot_client_take_screenshot(client, &bytes, &length)
		}
		guard let bytes, length > 0 else { throw JITError.device("The device sent an empty screenshot.") }
		defer { idevice_data_free(bytes, length) }
		return Data(bytes: bytes, count: Int(length))
	}

	/// Collecting takes minutes before the first byte arrives. `activity.count` is the bytes saved.
	func captureSysdiagnose(activity: DevActivity) throws -> URL {
		var service: OpaquePointer?
		try Self.check("Couldn't start the sysdiagnose") {
			diagnostics_service_connect_rsd(adapter, handshake, &service)
		}
		guard let service else { throw JITError.device("Couldn't start the sysdiagnose.") }
		defer { diagnostics_service_free(service) }

		var name: UnsafeMutablePointer<CChar>?
		var expected: UInt = 0
		var stream: OpaquePointer?
		try Self.check("Couldn't collect the sysdiagnose") {
			diagnostics_service_capture_sysdiagnose(service, false, &name, &expected, &stream)
		}
		defer {
			if let stream { sysdiagnose_stream_free(stream) }
			if let name { idevice_string_free(name) }
		}
		guard let stream else { throw JITError.device("The device didn't send a sysdiagnose.") }
		activity.touch()
		activity.setTotal(Int(expected))

		let url = try DevExport.newFile(named: name.map { String(cString: $0) } ?? "sysdiagnose.tar.gz")
		do {
			guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
				throw JITError.device("Couldn't create the sysdiagnose file.")
			}
			let output = try FileHandle(forWritingTo: url)
			defer { try? output.close() }

			while !activity.isStopped, expected == 0 || activity.count < Int(expected) {
				var chunk: UnsafeMutablePointer<UInt8>?
				var length: UInt = 0
				try Self.check("The sysdiagnose was cut off") { sysdiagnose_stream_next(stream, &chunk, &length) }
				guard let chunk, length > 0 else { break }
				defer { idevice_data_free(chunk, length) }
				try output.write(contentsOf: Data(bytes: chunk, count: Int(length)))
				activity.add(Int(length))
			}
			if activity.isStopped { throw CancellationError() }
			guard expected == 0 || activity.count >= Int(expected) else {
				throw JITError.device("The sysdiagnose was cut off. Keep Quill open and try again.")
			}
		} catch {
			try? FileManager.default.removeItem(at: url)
			throw error
		}
		return url
	}
}

#endif
