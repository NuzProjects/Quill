import SwiftUI
import NimbleViews
import IDeviceSwift

/// Settings → Advanced → Developer Tools: on-device Xcode replacements over the paired loopback tunnel.
struct DeveloperToolsView: View {
	@State private var _hasPairing = FileManager.default.fileExists(atPath: HeartbeatManager.pairingFile())
	@State private var _isVPNOn = VPNConnector.isVPNOn()
	@State private var _ddiMounted: Bool?
	@State private var _isMounting = false
	@State private var _alertMessage: String?

	var body: some View {
		NBList(.localized("Developer Tools")) {
			if !JITAvailability.isSupported {
				Section {} footer: {
					Text(JITError.unsupported.localizedDescription)
				}
			} else {
				NBSection(.localized("Tunnel Status")) {
					LabeledContent(.localized("Pairing File"), value: _hasPairing ? String.localized("Ready") : String.localized("Missing"))
					LabeledContent(.localized("VPN Tunnel"), value: _isVPNOn ? String.localized("On") : String.localized("Off"))
					LabeledContent(.localized("Developer Disk Image"), value: _ddiStatusText)
					Button {
						Task { await _mountDDI() }
					} label: {
						HStack {
							Label(.localized("Mount Developer Disk Image"), systemImage: "opticaldiscdrive")
							Spacer()
							if _isMounting { ProgressView() }
						}
					}
					.disabled(_isMounting)
					DeviceVPNButton()
				} footer: {
					Text(.localized("Uses the same pairing file and loopback VPN as idevice installs and Built-in JIT. Most launch, debug, and simulation tools require the developer disk image."))
				}

				NBSection(.localized("Launch & Test")) {
					NavigationLink(destination: XCUITestRunnerView()) {
						Label(.localized("Launch XCUITest Runner"), systemImage: "checkmark.diamond")
					}
					NavigationLink(destination: LaunchWithArgsView()) {
						Label(.localized("Launch with Args & Env"), systemImage: "terminal")
					}
				}

				NBSection(.localized("Observe")) {
					NavigationLink(destination: LiveConsoleView()) {
						Label(.localized("Live Console"), systemImage: "text.alignleft")
					}
					NavigationLink(destination: ProcessMonitorView()) {
						Label(.localized("Process & Energy Monitor"), systemImage: "cpu")
					}
					NavigationLink(destination: CrashReportsView()) {
						Label(.localized("Crash Reports & Sysdiagnose"), systemImage: "exclamationmark.triangle")
					}
					NavigationLink(destination: PacketCaptureView()) {
						Label(.localized("Packet Capture"), systemImage: "network")
					}
				}

				NBSection(.localized("Simulate & Device")) {
					NavigationLink(destination: LocationSimulationView()) {
						Label(.localized("Location Simulation"), systemImage: "location")
					}
					NavigationLink(destination: ConditionInducerView()) {
						Label(.localized("Network & Thermal Conditions"), systemImage: "antenna.radiowaves.left.and.right")
					}
					NavigationLink(destination: DeviceDiagnosticsView()) {
						Label(.localized("Diagnostics & Screenshot"), systemImage: "stethoscope")
					}
					NavigationLink(destination: ContainerBrowserAppsView()) {
						Label(.localized("Container File Browser"), systemImage: "folder")
					}
				}
			}
		}
		.task { await _refreshStatus() }
		.refreshable { await _refreshStatus() }
		.alert(.localized("Developer Tools"), isPresented: Binding(get: { _alertMessage != nil }, set: { if !$0 { _alertMessage = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(_alertMessage ?? "")
		}
	}

	private var _ddiStatusText: String {
		guard let mounted = _ddiMounted else { return .localized("Unknown") }
		return mounted ? .localized("Mounted") : .localized("Not mounted")
	}

	private func _refreshStatus() async {
		_hasPairing = FileManager.default.fileExists(atPath: HeartbeatManager.pairingFile())
		_isVPNOn = VPNConnector.isVPNOn()
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		guard _hasPairing, _isVPNOn else { _ddiMounted = nil; return }
		_ddiMounted = try? await DevTunnelRunner.run { try JITTunnel().isDiskImageMounted() }
		#endif
	}

	private func _mountDDI() async {
		_isMounting = true
		defer { _isMounting = false }
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			_ddiMounted = true
		} catch {
			_alertMessage = error.localizedDescription
		}
	}
}

// MARK: - XCUITest Runner

private struct XCUITestRunnerView: View {
	@State private var _apps: [DevInstalledApp] = []
	@State private var _selectedBundleID = ""
	@State private var _configPath = ""
	@State private var _arguments = ""
	@State private var _environment = "NSUnbufferedIO=YES"
	@State private var _isLoading = false
	@State private var _isLaunching = false
	@State private var _status: String?

	var body: some View {
		NBList(.localized("XCUITest Runner")) {
			NBSection(.localized("Runner Bundle")) {
				if !_apps.isEmpty {
					Picker(.localized("Installed App"), selection: $_selectedBundleID) {
						ForEach(_apps) { app in
							Text("\(app.name) (\(app.bundleID))").tag(app.bundleID)
						}
					}
				}
				TextField("com.example.AppUITests.xctrunner", text: $_selectedBundleID)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
				TextField("XCTestConfigurationFilePath (optional)", text: $_configPath)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
			} footer: {
				Text(.localized("Pick an installed runner app signed with get-task-allow. Quill mounts the developer disk image if needed, discovers testmanagerd over the RSD tunnel, and launches the runner with unbuffered I/O and memory limit disabled."))
			}

			NBSection(.localized("Arguments & Environment")) {
				TextField(.localized("Arguments (space-separated)"), text: $_arguments)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.font(.system(.body, design: .monospaced))
				TextEditor(text: $_environment)
					.frame(minHeight: 90)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.font(.system(.footnote, design: .monospaced))
			}

			Section {
				Button {
					Task { await _launch() }
				} label: {
					HStack {
						Label(.localized("Launch XCUITest Runner"), systemImage: "play.fill")
						Spacer()
						if _isLaunching { ProgressView() }
					}
				}
				.disabled(_isLaunching || _selectedBundleID.trimmingCharacters(in: .whitespaces).isEmpty)
			}

			if let _status {
				NBSection(.localized("Status")) {
					Text(_status).font(.footnote).textSelection(.enabled)
				}
			}
		}
		.task { await _loadApps() }
	}

	private func _loadApps() async {
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			let list = try await DevTunnelRunner.run { try JITTunnel().developerApps() }
			_apps = list.filter(\.isDebuggable)
			if _selectedBundleID.isEmpty {
				_selectedBundleID = _apps.first(where: { $0.bundleID.localizedCaseInsensitiveContains("xctrunner") || $0.bundleID.localizedCaseInsensitiveContains("uitest") })?.bundleID
					?? _apps.first?.bundleID ?? ""
			}
		} catch {
			_status = error.localizedDescription
		}
		#endif
	}

	private func _launch() async {
		_isLaunching = true
		defer { _isLaunching = false }
		let bundleID = _selectedBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
		let args = DeveloperToolsRules.parseArguments(_arguments)
		let env = DeveloperToolsRules.parseEnvironment(_environment)
		let config = _configPath
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			let result = try await DevTunnelRunner.run {
				try JITTunnel().launchXCUITestRunner(
					bundleID: bundleID,
					arguments: args,
					extraEnvironment: env,
					testConfigurationPath: config.isEmpty ? nil : config
				)
			}
			_status = result.note
		} catch {
			_status = error.localizedDescription
		}
		#else
		_status = JITError.unsupported.localizedDescription
		#endif
	}
}

// MARK: - Launch with Args & Env

private struct LaunchWithArgsView: View {
	@ObservedObject private var _presets = SigningPresets.shared
	@State private var _apps: [DevInstalledApp] = []
	@State private var _bundleID = ""
	@State private var _arguments = ""
	@State private var _environment = ""
	@State private var _killExisting = true
	@State private var _disableMemoryLimit = false
	@State private var _startSuspended = false
	@State private var _isLaunching = false
	@State private var _status: String?

	var body: some View {
		NBList(.localized("Launch with Args & Env")) {
			NBSection(.localized("App")) {
				if !_apps.isEmpty {
					Picker(.localized("Installed App"), selection: $_bundleID) {
						ForEach(_apps) { app in
							Text("\(app.name)\(app.isDebuggable ? "" : " (non-debug)")").tag(app.bundleID)
						}
					}
					.onChange(of: _bundleID) { newValue in
						let cfg = _presets.launchConfig(for: newValue)
						_arguments = cfg.arguments
						_environment = cfg.environment
					}
				}
				TextField("com.example.app", text: $_bundleID)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
			}

			NBSection(.localized("Launch Options")) {
				TextField(.localized("Arguments (e.g. -FIRDebugEnabled)"), text: $_arguments)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.font(.system(.body, design: .monospaced))
				TextEditor(text: $_environment)
					.frame(minHeight: 100)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.font(.system(.footnote, design: .monospaced))
				Toggle(.localized("Kill Existing Process"), isOn: $_killExisting)
				Toggle(.localized("Disable Memory Limit"), isOn: $_disableMemoryLimit)
				Toggle(.localized("Start Suspended"), isOn: $_startSuspended)
			} footer: {
				Text(.localized("One KEY=VALUE pair per line for environment variables. Saved per bundle ID automatically when you launch."))
			}

			Section {
				Button {
					Task { await _launch() }
				} label: {
					HStack {
						Label(.localized("Launch"), systemImage: "play.fill")
						Spacer()
						if _isLaunching { ProgressView() }
					}
				}
				.disabled(_isLaunching || _bundleID.trimmingCharacters(in: .whitespaces).isEmpty)
			}

			if let _status {
				NBSection(.localized("Result")) { Text(_status).font(.footnote).textSelection(.enabled) }
			}
		}
		.task { await _loadApps() }
	}

	private func _loadApps() async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			_apps = try await DevTunnelRunner.run { try JITTunnel().developerApps() }
			if _bundleID.isEmpty, let first = _apps.first(where: \.isDebuggable) ?? _apps.first {
				_bundleID = first.bundleID
				let cfg = _presets.launchConfig(for: first.bundleID)
				_arguments = cfg.arguments
				_environment = cfg.environment
			}
		} catch {
			_status = error.localizedDescription
		}
		#endif
	}

	private func _launch() async {
		_isLaunching = true
		defer { _isLaunching = false }
		let id = _bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
		_presets.saveLaunchConfig(.init(arguments: _arguments, environment: _environment), for: id)
		let args = DeveloperToolsRules.parseArguments(_arguments)
		let env = DeveloperToolsRules.parseEnvironment(_environment)
		let kill = _killExisting
		let disableMem = _disableMemoryLimit
		let suspended = _startSuspended
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			let pid = try await DevTunnelRunner.run {
				try JITTunnel().launchApp(
					bundleID: id,
					arguments: args,
					environment: env,
					startSuspended: suspended,
					killExisting: kill,
					disableMemoryLimit: disableMem
				)
			}
			_status = "Launched \(id) (PID \(pid))."
		} catch {
			_status = error.localizedDescription
		}
		#else
		_status = JITError.unsupported.localizedDescription
		#endif
	}
}

// MARK: - Live Console

private final class ConsoleStopFlag: @unchecked Sendable {
	private let lock = NSLock()
	private var stopped = false
	func stop() { lock.lock(); stopped = true; lock.unlock() }
	var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
}

private struct LiveConsoleView: View {
	@State private var _entries: [DeveloperToolsRules.LogEntry] = []
	@State private var _query = ""
	@State private var _pidText = ""
	@State private var _minLevel = "All"
	@State private var _isStreaming = false
	@State private var _stopFlag: ConsoleStopFlag?
	@State private var _error: String?

	private var filtered: [DeveloperToolsRules.LogEntry] {
		let pid = UInt32(_pidText.trimmingCharacters(in: .whitespaces))
		return _entries.filter { DeveloperToolsRules.matches($0, query: _query, pidFilter: pid, minimumLevel: _minLevel) }
	}

	var body: some View {
		NBList(.localized("Live Console")) {
			NBSection(.localized("Controls")) {
				HStack {
					Button(_isStreaming ? String.localized("Stop") : String.localized("Start"), systemImage: _isStreaming ? "stop.fill" : "play.fill") {
						if _isStreaming { _stop() } else { _start() }
					}
					Spacer()
					Button(.localized("Export")) { _export() }
						.disabled(_entries.isEmpty)
					Button(.localized("Clear"), role: .destructive) { _entries.removeAll() }
						.disabled(_entries.isEmpty)
				}
				TextField(.localized("Filter text or subsystem"), text: $_query)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
				HStack {
					TextField(.localized("PID (optional)"), text: $_pidText)
						.keyboardType(.numberPad)
					Picker(.localized("Level"), selection: $_minLevel) {
						ForEach(["All", "Debug", "Info", "Notice", "Error", "Fault"], id: \.self) { Text($0).tag($0) }
					}
					.pickerStyle(.menu)
				}
			}

			if let _error {
				Section { Text(_error).font(.footnote).foregroundStyle(.red) }
			}

			NBSection(.localized("Logs"), secondary: "\(filtered.count)") {
				ForEach(filtered.reversed()) { entry in
					VStack(alignment: .leading, spacing: 2) {
						HStack {
							Text(entry.process.isEmpty ? "PID \(entry.pid)" : "\(entry.process) (\(entry.pid))")
								.font(.caption.weight(.semibold))
							Spacer()
							Text(entry.level)
								.font(.caption2)
								.foregroundStyle(entry.level == "Error" || entry.level == "Fault" ? .red : .secondary)
						}
						if let sub = entry.subsystem, !sub.isEmpty {
							Text(sub).font(.caption2).foregroundStyle(.secondary)
						}
						Text(entry.message)
							.font(.system(.caption, design: .monospaced))
							.textSelection(.enabled)
					}
				}
			}
		}
		.onDisappear { _stop() }
	}

	private func _start() {
		_error = nil
		let flag = ConsoleStopFlag()
		_stopFlag = flag
		_isStreaming = true
		let targetPID = UInt32(_pidText.trimmingCharacters(in: .whitespaces))
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		Task {
			do {
				try await DevTunnelRunner.prepare()
				try await DevTunnelRunner.run {
					try JITTunnel().streamLogs(
						pid: targetPID,
						onEntry: { entry in
							DispatchQueue.main.async {
								_entries.append(entry)
								if _entries.count > 1000 { _entries.removeFirst(_entries.count - 1000) }
							}
						},
						shouldStop: { flag.isStopped }
					)
				}
			} catch {
				_error = error.localizedDescription
			}
			_isStreaming = false
		}
		#else
		_error = JITError.unsupported.localizedDescription
		_isStreaming = false
		#endif
	}

	private func _stop() {
		_stopFlag?.stop()
		_stopFlag = nil
		_isStreaming = false
	}

	private func _export() {
		let text = filtered.map { "[\($0.level)] \($0.process)(\($0.pid)): \($0.message)" }.joined(separator: "\n")
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("quill-console.log")
		try? text.write(to: url, atomically: true, encoding: .utf8)
		UIActivityViewController.show(activityItems: [url])
	}
}

// MARK: - Process & Energy Monitor

private struct ProcessMonitorView: View {
	@State private var _processes: [DevRunningProcess] = []
	@State private var _energy: [UInt32: DevEnergySample] = [:]
	@State private var _appsOnly = true
	@State private var _search = ""
	@State private var _isLoading = false
	@State private var _isSampling = false
	@State private var _message: String?

	private var visible: [DevRunningProcess] {
		_processes.filter { proc in
			if _appsOnly && !proc.isApplication { return false }
			if _search.isEmpty { return true }
			return proc.name.localizedCaseInsensitiveContains(_search) || String(proc.pid).contains(_search)
		}
	}

	var body: some View {
		NBList(.localized("Processes")) {
			Section {
				Toggle(.localized("Apps Only"), isOn: $_appsOnly)
				TextField(.localized("Search name or PID"), text: $_search)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
				Button {
					Task { await _sampleVisible() }
				} label: {
					HStack {
						Label(.localized("Sample Energy (2s)"), systemImage: "flame")
						Spacer()
						if _isSampling { ProgressView() }
					}
				}
				.disabled(_isSampling || visible.isEmpty)
			}

			if let _message {
				Section { Text(_message).font(.footnote).foregroundStyle(.secondary) }
			}

			NBSection(.localized("Running"), secondary: "\(visible.count)") {
				if _isLoading {
					ProgressView().frame(maxWidth: .infinity)
				}
				ForEach(visible) { proc in
					VStack(alignment: .leading, spacing: 3) {
						HStack {
							Text(proc.name).font(.body)
							Spacer()
							Text("PID \(proc.pid)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
						}
						if let sample = _energy[proc.pid] {
							Text("Energy: \(DeveloperToolsRules.formatEnergy(sample.total)) (CPU \(DeveloperToolsRules.formatEnergy(sample.cpu)), Net \(DeveloperToolsRules.formatEnergy(sample.networking)))")
								.font(.caption2).foregroundStyle(.orange)
						}
					}
					.swipeActions {
						Button("SIGKILL", role: .destructive) { Task { await _signal(9, pid: proc.pid) } }
						Button("SIGTERM") { Task { await _signal(15, pid: proc.pid) } }.tint(.orange)
					}
				}
			}
		}
		.task { await _load() }
		.refreshable { await _load() }
	}

	private func _load() async {
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			_processes = try await DevTunnelRunner.run { try JITTunnel().runningProcesses() }
			_message = nil
		} catch {
			_message = error.localizedDescription
		}
		#else
		_message = JITError.unsupported.localizedDescription
		#endif
	}

	private func _sampleVisible() async {
		_isSampling = true
		defer { _isSampling = false }
		let pids = Array(visible.prefix(20).map(\.pid))
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			let samples = try await DevTunnelRunner.run { try JITTunnel().sampleEnergy(pids: pids) }
			for s in samples { _energy[s.pid] = s }
		} catch {
			_message = error.localizedDescription
		}
		#endif
	}

	private func _signal(_ sig: Int32, pid: UInt32) async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.run { try JITTunnel().sendSignal(sig, to: pid) }
			_message = "Sent signal \(sig) to PID \(pid)."
			await _load()
		} catch {
			_message = error.localizedDescription
		}
		#endif
	}
}

// MARK: - Crash Reports & Sysdiagnose

private struct CrashReportsView: View {
	@State private var _files: [String] = []
	@State private var _isLoading = false
	@State private var _isCapturing = false
	@State private var _message: String?

	var body: some View {
		NBList(.localized("Crash Reports")) {
			Section {
				Button {
					Task { await _captureSysdiagnose() }
				} label: {
					HStack {
						Label(.localized("Capture Sysdiagnose"), systemImage: "doc.zipper")
						Spacer()
						if _isCapturing { ProgressView() }
					}
				}
				.disabled(_isCapturing)
			} footer: {
				Text(.localized("Sysdiagnose captures a full iOS diagnostic archive and can take a few minutes."))
			}

			if let _message {
				Section { Text(_message).font(.footnote).foregroundStyle(.secondary) }
			}

			NBSection(.localized("Device Reports"), secondary: "\(_files.count)") {
				if _isLoading { ProgressView().frame(maxWidth: .infinity) }
				ForEach(_files, id: \.self) { name in
					Button {
						Task { await _export(name) }
					} label: {
						Label(name, systemImage: "doc.text")
							.lineLimit(1)
							.truncationMode(.middle)
					}
					.swipeActions {
						Button(.localized("Delete"), role: .destructive) {
							Task { await _delete(name) }
						}
					}
				}
			}
		}
		.task { await _load() }
		.refreshable { await _load() }
	}

	private func _load() async {
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			_files = try await DevTunnelRunner.run { try JITTunnel().listCrashReports() }
			_message = nil
		} catch {
			_message = error.localizedDescription
		}
		#else
		_message = JITError.unsupported.localizedDescription
		#endif
	}

	private func _export(_ name: String) async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			let data = try await DevTunnelRunner.run { try JITTunnel().pullCrashReport(name: name) }
			let url = FileManager.default.temporaryDirectory.appendingPathComponent(URL(fileURLWithPath: name).lastPathComponent)
			try data.write(to: url, options: .atomic)
			UIActivityViewController.show(activityItems: [url])
		} catch {
			_message = error.localizedDescription
		}
		#endif
	}

	private func _delete(_ name: String) async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.run { try JITTunnel().removeCrashReport(name: name) }
			_files.removeAll { $0 == name }
		} catch {
			_message = error.localizedDescription
		}
		#endif
	}

	private func _captureSysdiagnose() async {
		_isCapturing = true
		defer { _isCapturing = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			let dir = FileManager.default.temporaryDirectory
			let file = try await DevTunnelRunner.run { try JITTunnel().captureSysdiagnose(to: dir) }
			UIActivityViewController.show(activityItems: [file])
		} catch {
			_message = error.localizedDescription
		}
		#endif
	}
}

// MARK: - Packet Capture

private struct PacketCaptureView: View {
	@State private var _maxPackets = 500
	@State private var _isRecording = false
	@State private var _stopFlag: ConsoleStopFlag?
	@State private var _status: String?

	var body: some View {
		NBList(.localized("Packet Capture")) {
			NBSection(.localized("Capture")) {
				Stepper(value: $_maxPackets, in: 50...5000, step: 50) {
					Text(String(format: .localized("Limit: %lld packets"), _maxPackets))
				}
				Button(_isRecording ? String.localized("Stop & Export") : String.localized("Start Capture"), systemImage: _isRecording ? "stop.fill" : "record.circle") {
					if _isRecording { _stopFlag?.stop() } else { _start() }
				}
			} footer: {
				Text(.localized("Records traffic from the paired device via pcapd and exports a standard .pcap file compatible with Wireshark."))
			}
			if let _status {
				NBSection(.localized("Status")) { Text(_status).font(.footnote) }
			}
		}
		.onDisappear { _stopFlag?.stop() }
	}

	private func _start() {
		let flag = ConsoleStopFlag()
		_stopFlag = flag
		_isRecording = true
		_status = .localized("Capturing packets…")
		let limit = _maxPackets
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("quill-capture.pcap")
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		Task {
			do {
				try await DevTunnelRunner.prepare()
				let count = try await DevTunnelRunner.run {
					try JITTunnel().capturePackets(to: url, maxPackets: limit, shouldStop: { flag.isStopped })
				}
				_status = String(format: .localized("Captured %lld packets."), count)
				UIActivityViewController.show(activityItems: [url])
			} catch {
				_status = error.localizedDescription
			}
			_isRecording = false
			_stopFlag = nil
		}
		#else
		_status = JITError.unsupported.localizedDescription
		_isRecording = false
		#endif
	}
}

// MARK: - Location Simulation

private struct LocationSimulationView: View {
	@State private var _latitude = "37.3346"
	@State private var _longitude = "-122.0090"
	@State private var _status: String?

	private let _presets: [(String, String, String)] = [
		("Cupertino", "37.3346", "-122.0090"),
		("Tokyo", "35.6762", "139.6503"),
		("London", "51.5072", "-0.1276"),
		("New York", "40.7128", "-74.0060")
	]

	var body: some View {
		NBList(.localized("Location Simulation")) {
			NBSection(.localized("Coordinates")) {
				TextField(.localized("Latitude"), text: $_latitude).keyboardType(.numbersAndPunctuation)
				TextField(.localized("Longitude"), text: $_longitude).keyboardType(.numbersAndPunctuation)
				Button(.localized("Set Simulated Location"), systemImage: "location.fill") {
					Task { await _set() }
				}
				Button(.localized("Clear Simulation"), systemImage: "location.slash", role: .destructive) {
					Task { await _clear() }
				}
			}

			NBSection(.localized("Presets")) {
				ForEach(_presets, id: \.0) { preset in
					Button("\(preset.0) (\(preset.1), \(preset.2))") {
						_latitude = preset.1
						_longitude = preset.2
					}
				}
			}

			if let _status {
				NBSection(.localized("Status")) { Text(_status).font(.footnote) }
			}
		}
	}

	private func _set() async {
		guard let lat = Double(_latitude.trimmingCharacters(in: .whitespaces)),
		      let lon = Double(_longitude.trimmingCharacters(in: .whitespaces)) else {
			_status = .localized("Enter valid decimal latitude and longitude.")
			return
		}
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			try await DevTunnelRunner.run { try JITTunnel().setSimulatedLocation(latitude: lat, longitude: lon) }
			_status = "Simulated location set to \(lat), \(lon)."
		} catch {
			_status = error.localizedDescription
		}
		#else
		_status = JITError.unsupported.localizedDescription
		#endif
	}

	private func _clear() async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			try await DevTunnelRunner.run { try JITTunnel().clearSimulatedLocation() }
			_status = .localized("Simulated location cleared.")
		} catch {
			_status = error.localizedDescription
		}
		#else
		_status = JITError.unsupported.localizedDescription
		#endif
	}
}

// MARK: - Condition Inducer

private struct ConditionInducerView: View {
	@State private var _groups: [DevConditionGroup] = []
	@State private var _activeProfile: String?
	@State private var _isLoading = false
	@State private var _status: String?

	var body: some View {
		NBList(.localized("Network & Conditions")) {
			Section {
				Button(.localized("Disable Active Condition"), systemImage: "xmark.circle", role: .destructive) {
					Task { await _disable() }
				}
			}

			if let _status {
				Section { Text(_status).font(.footnote).foregroundStyle(.secondary) }
			}

			if _isLoading { ProgressView().frame(maxWidth: .infinity) }

			ForEach(_groups) { group in
				NBSection(group.identifier) {
					ForEach(group.profiles) { profile in
						Button {
							Task { await _enable(group: group.identifier, profile: profile.identifier) }
						} label: {
							HStack {
								VStack(alignment: .leading) {
									Text(profile.identifier).foregroundStyle(.primary)
									Text(profile.description).font(.caption).foregroundStyle(.secondary)
								}
								Spacer()
								if _activeProfile == profile.identifier {
									Image(systemName: "checkmark").foregroundStyle(.tint)
								}
							}
						}
					}
				}
			}
		}
		.task { await _load() }
	}

	private func _load() async {
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			_groups = try await DevTunnelRunner.run { try JITTunnel().availableConditions() }
		} catch {
			_status = error.localizedDescription
		}
		#else
		_status = JITError.unsupported.localizedDescription
		#endif
	}

	private func _enable(group: String, profile: String) async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.run { try JITTunnel().enableCondition(groupIdentifier: group, profileIdentifier: profile) }
			_activeProfile = profile
			_status = "Enabled \(profile)."
		} catch {
			_status = error.localizedDescription
		}
		#endif
	}

	private func _disable() async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.run { try JITTunnel().disableCondition() }
			_activeProfile = nil
			_status = .localized("Condition disabled.")
		} catch {
			_status = error.localizedDescription
		}
		#endif
	}
}

// MARK: - Diagnostics & Screenshot

private struct DeviceDiagnosticsView: View {
	@State private var _summary: DevDeviceSummary?
	@State private var _isLoading = false
	@State private var _status: String?
	@State private var _confirmRestart = false

	var body: some View {
		NBList(.localized("Diagnostics")) {
			NBSection(.localized("Actions")) {
				Button(.localized("Take Screenshot"), systemImage: "camera") {
					Task { await _screenshot() }
				}
				Button(.localized("Reveal Developer Mode"), systemImage: "eye") {
					Task { await _revealDevMode() }
				}
				Button(.localized("Enable Developer Mode"), systemImage: "hammer") {
					Task { await _enableDevMode() }
				}
				Button(.localized("Restart Device"), systemImage: "arrow.clockwise", role: .destructive) {
					_confirmRestart = true
				}
			}

			if let _status {
				Section { Text(_status).font(.footnote).foregroundStyle(.secondary) }
			}

			if _isLoading { ProgressView().frame(maxWidth: .infinity) }

			if let summary = _summary {
				if let kernel = summary.kernelName {
					NBSection(.localized("Kernel")) {
						Text(kernel).font(.caption.monospaced()).textSelection(.enabled)
					}
				}
				if !summary.gestalt.isEmpty {
					NBSection(.localized("Device Identity")) {
						ForEach(summary.gestalt.keys.sorted(), id: \.self) { key in
							LabeledContent(key, value: summary.gestalt[key] ?? "")
						}
					}
				}
				if !summary.battery.isEmpty {
					NBSection(.localized("Battery")) {
						ForEach(summary.battery.keys.sorted(), id: \.self) { key in
							LabeledContent(key, value: summary.battery[key] ?? "")
						}
					}
				}
			}
		}
		.task { await _load() }
		.refreshable { await _load() }
		.confirmationDialog(.localized("Restart this device now?"), isPresented: $_confirmRestart, titleVisibility: .visible) {
			Button(.localized("Restart"), role: .destructive) {
				Task { await _restart() }
			}
		}
	}

	private func _load() async {
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			_summary = try await DevTunnelRunner.run { try JITTunnel().deviceSummary() }
		} catch {
			_status = error.localizedDescription
		}
		#else
		_status = JITError.unsupported.localizedDescription
		#endif
	}

	private func _screenshot() async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			let data = try await DevTunnelRunner.run { try JITTunnel().takeScreenshot() }
			let url = FileManager.default.temporaryDirectory.appendingPathComponent("quill-screenshot.png")
			try data.write(to: url, options: .atomic)
			UIActivityViewController.show(activityItems: [url])
		} catch {
			_status = error.localizedDescription
		}
		#endif
	}

	private func _revealDevMode() async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.run { try JITTunnel().revealDeveloperMode() }
			_status = .localized("Developer Mode revealed in Settings → Privacy & Security.")
		} catch {
			_status = error.localizedDescription
		}
		#endif
	}

	private func _enableDevMode() async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.run { try JITTunnel().enableDeveloperMode() }
			_status = .localized("Requested Developer Mode enable. Follow the prompt on device.")
		} catch {
			_status = error.localizedDescription
		}
		#endif
	}

	private func _restart() async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.run { try JITTunnel().restartDevice() }
		} catch {
			_status = error.localizedDescription
		}
		#endif
	}
}

// MARK: - Container File Browser

private struct ContainerBrowserAppsView: View {
	@State private var _apps: [AppDataApp] = []
	@State private var _error: String?

	var body: some View {
		NBList(.localized("Container Browser")) {
			if let _error {
				Section { Text(_error).font(.footnote).foregroundStyle(.secondary) }
			}
			ForEach(_apps, id: \.bundleID) { app in
				NavigationLink(destination: ContainerDirectoryView(app: app, path: "")) {
					VStack(alignment: .leading) {
						Text(app.name)
						Text(app.bundleID).font(.caption).foregroundStyle(.secondary)
					}
				}
			}
		}
		.task { await _load() }
	}

	private func _load() async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			_apps = try await DevTunnelRunner.run { try JITTunnel().appDataApps() }
		} catch {
			_error = error.localizedDescription
		}
		#else
		_error = JITError.unsupported.localizedDescription
		#endif
	}
}

private struct ContainerDirectoryView: View {
	let app: AppDataApp
	let path: String

	struct Entry: Identifiable {
		var id: String { name }
		let name: String
		let isDirectory: Bool
		let size: Int64
	}

	@State private var _entries: [Entry] = []
	@State private var _error: String?
	@State private var _renameTarget: Entry?
	@State private var _newName = ""

	var body: some View {
		NBList(path.isEmpty ? app.name : URL(fileURLWithPath: path).lastPathComponent) {
			if let _error {
				Section { Text(_error).font(.footnote).foregroundStyle(.red) }
			}
			ForEach(_entries) { entry in
				let full = path.isEmpty ? entry.name : "\(path)/\(entry.name)"
				Group {
					if entry.isDirectory {
						NavigationLink(destination: ContainerDirectoryView(app: app, path: full)) {
							Label(entry.name, systemImage: "folder")
						}
					} else {
						Button {
							Task { await _export(full) }
						} label: {
							HStack {
								Label(entry.name, systemImage: "doc")
								Spacer()
								Text(DeveloperToolsRules.formatByteCount(entry.size))
									.font(.caption).foregroundStyle(.secondary)
							}
						}
					}
				}
				.swipeActions {
					Button(.localized("Delete"), role: .destructive) {
						Task { await _delete(full, name: entry.name) }
					}
					Button(.localized("Rename")) {
						_newName = entry.name
						_renameTarget = entry
					}.tint(.blue)
				}
			}
		}
		.task { await _load() }
		.refreshable { await _load() }
		.alert(.localized("Rename"), isPresented: Binding(get: { _renameTarget != nil }, set: { if !$0 { _renameTarget = nil } })) {
			TextField(.localized("New Name"), text: $_newName)
			Button(.localized("Cancel"), role: .cancel) {}
			Button(.localized("Save")) {
				if let target = _renameTarget { Task { await _rename(target) } }
			}
		}
	}

	private func _load() async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			let bundleID = app.bundleID
			let access = app.access
			let dir = path
			_entries = try await DevTunnelRunner.run {
				let tunnel = try JITTunnel()
				let files = try tunnel.appFiles(of: bundleID, access: access)
				return try files.list(dir).compactMap { name -> Entry? in
					let full = dir.isEmpty ? name : "\(dir)/\(name)"
					let info = try? files.info(full)
					return Entry(name: name, isDirectory: info?.isDirectory ?? false, size: info?.size ?? 0)
				}.sorted {
					if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
					return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
				}
			}
			_error = nil
		} catch {
			_error = error.localizedDescription
		}
		#else
		_error = JITError.unsupported.localizedDescription
		#endif
	}

	private func _export(_ full: String) async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			let bundleID = app.bundleID
			let access = app.access
			let dest = FileManager.default.temporaryDirectory.appendingPathComponent(URL(fileURLWithPath: full).lastPathComponent)
			try await DevTunnelRunner.run {
				let tunnel = try JITTunnel()
				let files = try tunnel.appFiles(of: bundleID, access: access)
				try files.download(full, to: dest)
			}
			UIActivityViewController.show(activityItems: [dest])
		} catch {
			_error = error.localizedDescription
		}
		#endif
	}

	private func _delete(_ full: String, name: String) async {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			let bundleID = app.bundleID
			let access = app.access
			try await DevTunnelRunner.run {
				let tunnel = try JITTunnel()
				let files = try tunnel.appFiles(of: bundleID, access: access)
				try files.remove(full)
			}
			_entries.removeAll { $0.name == name }
		} catch {
			_error = error.localizedDescription
		}
		#endif
	}

	private func _rename(_ target: Entry) async {
		let trimmed = _newName.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.isEmpty, trimmed != target.name else { return }
		let oldFull = path.isEmpty ? target.name : "\(path)/\(target.name)"
		let newFull = path.isEmpty ? trimmed : "\(path)/\(trimmed)"
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			let bundleID = app.bundleID
			let access = app.access
			try await DevTunnelRunner.run {
				let tunnel = try JITTunnel()
				let files = try tunnel.appFiles(of: bundleID, access: access)
				try files.rename(from: oldFull, to: newFull)
			}
			await _load()
		} catch {
			_error = error.localizedDescription
		}
		#endif
	}
}
