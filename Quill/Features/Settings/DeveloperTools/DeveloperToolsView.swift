import SwiftUI
import NimbleViews
import IDeviceSwift

/// Settings → Advanced → Developer Tools: on-device Xcode replacements over the paired loopback tunnel.
struct DeveloperToolsView: View {
	var body: some View {
		NBList(.localized("Developer Tools")) {
			if !JITAvailability.isSupported {
				Section {} footer: {
					Text(JITError.unsupported.localizedDescription)
				}
			} else {
				NBSection(.localized("Launch & Test")) {
					NavigationLink(destination: XCUITestRunnerView()) {
						_toolRow(.localized("Launch XCUITest Runner"), detail: .localized("Run an installed test runner"), systemImage: "checkmark.diamond")
					}
					NavigationLink(destination: LaunchWithArgsView()) {
						_toolRow(.localized("Launch with Args & Env"), detail: .localized("Custom flags and variables"), systemImage: "terminal")
					}
				}

				NBSection(.localized("Observe")) {
					NavigationLink(destination: LiveConsoleView()) {
						_toolRow(.localized("Live Console"), detail: .localized("Stream system and app logs"), systemImage: "text.alignleft")
					}
					NavigationLink(destination: ProcessMonitorView()) {
						_toolRow(.localized("Process & Energy Monitor"), detail: .localized("PIDs, signals and energy"), systemImage: "cpu")
					}
					NavigationLink(destination: CrashReportsView()) {
						_toolRow(.localized("Crash Reports & Sysdiagnose"), detail: .localized("Export logs and archives"), systemImage: "exclamationmark.triangle")
					}
					NavigationLink(destination: PacketCaptureView()) {
						_toolRow(.localized("Packet Capture"), detail: .localized("Save a .pcap for Wireshark"), systemImage: "network")
					}
				}

				NBSection(.localized("Simulate & Device")) {
					NavigationLink(destination: LocationSimulationView()) {
						_toolRow(.localized("Location Simulation"), detail: .localized("Set GPS coordinates"), systemImage: "location")
					}
					NavigationLink(destination: ConditionInducerView()) {
						_toolRow(.localized("Network & Thermal Conditions"), detail: .localized("Throttle network or device"), systemImage: "antenna.radiowaves.left.and.right")
					}
					NavigationLink(destination: DeviceDiagnosticsView()) {
						_toolRow(.localized("Diagnostics & Screenshot"), detail: .localized("Battery, identity and capture"), systemImage: "stethoscope")
					}
					NavigationLink(destination: ContainerBrowserAppsView()) {
						_toolRow(.localized("Container File Browser"), detail: .localized("Browse, rename and delete files"), systemImage: "folder")
					}
				} footer: {
					Text(.localized("Uses your pairing file and VPN from Settings → Installation → Setup. Mounts the developer disk image automatically when needed."))
				}
			}
		}
	}

	private func _toolRow(_ title: String, detail: String, systemImage: String) -> some View {
		Label {
			VStack(alignment: .leading, spacing: 2) {
				Text(title)
					.foregroundStyle(.primary)
				Text(detail)
					.font(.footnote)
					.foregroundStyle(.secondary)
			}
		} icon: {
			Image(systemName: systemImage)
		}
	}
}

// MARK: - XCUITest Runner

private struct XCUITestRunnerView: View {
	@ObservedObject private var _cache = DevToolsCache.shared
	@State private var _selectedBundleID = ""
	@State private var _configPath = ""
	@State private var _arguments = ""
	@State private var _environment = "NSUnbufferedIO=YES"
	@State private var _isLoading = false
	@State private var _isLaunching = false
	@State private var _status: String?
	@State private var _failure: String?

	private var _debuggableApps: [DevInstalledApp] {
		_cache.installedApps.filter(\.isDebuggable)
	}

	var body: some View {
		NBList(.localized("XCUITest Runner")) {
			NBSection(.localized("Runner Bundle")) {
				if !_debuggableApps.isEmpty {
					Picker(.localized("Installed App"), selection: $_selectedBundleID) {
						ForEach(_debuggableApps) { app in
							Text("\(app.name) (\(app.bundleID))").tag(app.bundleID)
						}
					}
				} else if _isLoading {
					HStack(spacing: 10) {
						ProgressView()
						Text(.localized("Loading debuggable apps…"))
							.font(.footnote)
							.foregroundStyle(.secondary)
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
			} footer: {
				Text(.localized("One KEY=VALUE pair per line for environment variables."))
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
				NBSection(.localized("Result")) {
					Text(_status)
						.font(.footnote)
						.foregroundStyle(.secondary)
						.textSelection(.enabled)
				}
			}
		}
		.task {
			_selectDefaultIfNeeded()
			if _cache.installedApps.isEmpty { await _loadApps() }
		}
		.refreshable { await _loadApps() }
		.alert(.localized("Couldn't Launch Runner"), isPresented: Binding(get: { _failure != nil }, set: { if !$0 { _failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(_failure ?? "")
		}
	}

	private func _selectDefaultIfNeeded() {
		guard _selectedBundleID.isEmpty else { return }
		_selectedBundleID = _debuggableApps.first(where: { $0.bundleID.localizedCaseInsensitiveContains("xctrunner") || $0.bundleID.localizedCaseInsensitiveContains("uitest") })?.bundleID
			?? _debuggableApps.first?.bundleID ?? ""
	}

	private func _loadApps() async {
		guard !_isLoading else { return }
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			_cache.installedApps = try await DevTunnelRunner.run { try JITTunnel().developerApps() }
			_selectDefaultIfNeeded()
		} catch JITError.pairingRefused {
			PairingHealth.offer()
		} catch {
			if _cache.installedApps.isEmpty { _status = error.localizedDescription }
		}
		#endif
	}

	private func _launch() async {
		guard !_isLaunching else { return }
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
		} catch JITError.pairingRefused {
			PairingHealth.offer()
		} catch {
			_failure = error.localizedDescription
		}
		#else
		_failure = JITError.unsupported.localizedDescription
		#endif
	}
}

// MARK: - Launch with Args & Env

private struct LaunchWithArgsView: View {
	@ObservedObject private var _presets = SigningPresets.shared
	@ObservedObject private var _cache = DevToolsCache.shared
	@State private var _bundleID = ""
	@State private var _arguments = ""
	@State private var _environment = ""
	@State private var _killExisting = true
	@State private var _disableMemoryLimit = false
	@State private var _startSuspended = false
	@State private var _isLoading = false
	@State private var _isLaunching = false
	@State private var _status: String?
	@State private var _failure: String?

	var body: some View {
		NBList(.localized("Launch with Args & Env")) {
			NBSection(.localized("App")) {
				if !_cache.installedApps.isEmpty {
					Picker(.localized("Installed App"), selection: $_bundleID) {
						ForEach(_cache.installedApps) { app in
							Text("\(app.name)\(app.isDebuggable ? "" : " (non-debug)")").tag(app.bundleID)
						}
					}
					.onChange(of: _bundleID) { newValue in
						let cfg = _presets.launchConfig(for: newValue)
						_arguments = cfg.arguments
						_environment = cfg.environment
					}
				} else if _isLoading {
					HStack(spacing: 10) {
						ProgressView()
						Text(.localized("Loading installed apps…"))
							.font(.footnote)
							.foregroundStyle(.secondary)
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
				NBSection(.localized("Result")) {
					Text(_status)
						.font(.footnote)
						.foregroundStyle(.secondary)
						.textSelection(.enabled)
				}
			}
		}
		.task {
			_selectDefaultIfNeeded()
			if _cache.installedApps.isEmpty { await _loadApps() }
		}
		.refreshable { await _loadApps() }
		.alert(.localized("Couldn't Launch App"), isPresented: Binding(get: { _failure != nil }, set: { if !$0 { _failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(_failure ?? "")
		}
	}

	private func _selectDefaultIfNeeded() {
		if _bundleID.isEmpty, let first = _cache.installedApps.first(where: \.isDebuggable) ?? _cache.installedApps.first {
			_bundleID = first.bundleID
			let cfg = _presets.launchConfig(for: first.bundleID)
			_arguments = cfg.arguments
			_environment = cfg.environment
		}
	}

	private func _loadApps() async {
		guard !_isLoading else { return }
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			_cache.installedApps = try await DevTunnelRunner.run { try JITTunnel().developerApps() }
			_selectDefaultIfNeeded()
		} catch JITError.pairingRefused {
			PairingHealth.offer()
		} catch {
			if _cache.installedApps.isEmpty { _status = error.localizedDescription }
		}
		#endif
	}

	private func _launch() async {
		guard !_isLaunching else { return }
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
		} catch JITError.pairingRefused {
			PairingHealth.offer()
		} catch {
			_failure = error.localizedDescription
		}
		#else
		_failure = JITError.unsupported.localizedDescription
		#endif
	}
}

// MARK: - Live Console

private struct LiveConsoleView: View {
	@State private var _entries: [DeveloperToolsRules.LogEntry] = []
	@State private var _query = ""
	@State private var _pidText = ""
	@State private var _minLevel = "All"
	@State private var _isStreaming = false
	@State private var _isConnecting = false
	@State private var _stopFlag: DevStreamStopFlag?
	@State private var _error: String?

	private var filtered: [DeveloperToolsRules.LogEntry] {
		let pid = UInt32(_pidText.trimmingCharacters(in: .whitespaces))
		return _entries.filter { DeveloperToolsRules.matches($0, query: _query, pidFilter: pid, minimumLevel: _minLevel) }
	}

	var body: some View {
		NBList(.localized("Live Console")) {
			NBSection(.localized("Controls")) {
				Button {
					if _isStreaming { _stop() } else { _start() }
				} label: {
					HStack {
						Label(
							_isConnecting ? String.localized("Connecting…") : (_isStreaming ? String.localized("Stop Streaming") : String.localized("Start Streaming")),
							systemImage: _isStreaming ? "stop.fill" : "play.fill"
						)
						Spacer()
						if _isConnecting { ProgressView() }
					}
				}
				.disabled(_isConnecting)
				Button(.localized("Export Logs"), systemImage: "square.and.arrow.up") { _export() }
					.disabled(_entries.isEmpty)
				Button(.localized("Clear"), systemImage: "trash", role: .destructive) { _entries.removeAll() }
					.disabled(_entries.isEmpty)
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
			} footer: {
				Text(.localized("Streams live device logs over os_trace_relay in batches so scrolling stays smooth. Keeps the newest 300 entries."))
			}

			if let _error {
				Section {
					Label(_error, systemImage: "exclamationmark.triangle")
						.font(.footnote)
						.foregroundStyle(.red)
				}
			}

			NBSection(.localized("Logs"), secondary: filtered.isEmpty ? nil : "\(filtered.count)") {
				if filtered.isEmpty {
					Text(_isStreaming ? String.localized("Waiting for logs…") : String.localized("Tap Start Streaming to watch device logs."))
						.font(.footnote)
						.foregroundStyle(.secondary)
				} else {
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
								Text(sub)
									.font(.caption2)
									.foregroundStyle(.secondary)
							}
							Text(entry.message)
								.font(.system(.caption, design: .monospaced))
						}
					}
				}
			}
		}
		.onDisappear { _stop() }
	}

	private func _start() {
		guard !_isStreaming, !_isConnecting else { return }
		_error = nil
		let flag = DevStreamStopFlag()
		_stopFlag = flag
		_isConnecting = true
		_isStreaming = true
		let targetPID = UInt32(_pidText.trimmingCharacters(in: .whitespaces))
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		Task {
			do {
				try await DevTunnelRunner.prepare()
				await MainActor.run {
					if _stopFlag === flag { _isConnecting = false }
				}
				guard !flag.isStopped else { return }
				try await DevTunnelRunner.run(timeout: nil) {
					try JITTunnel().streamLogs(
						pid: targetPID,
						onBatch: { batch in
							DispatchQueue.main.async {
								guard _stopFlag === flag else { return }
								_entries.append(contentsOf: batch)
								if _entries.count > 300 {
									_entries.removeFirst(_entries.count - 300)
								}
							}
						},
						shouldStop: { flag.isStopped }
					)
				}
			} catch JITError.pairingRefused {
				PairingHealth.offer()
			} catch {
				if _stopFlag === flag { _error = error.localizedDescription }
			}
			if _stopFlag === flag {
				_isConnecting = false
				_isStreaming = false
				_stopFlag = nil
			}
		}
		#else
		_error = JITError.unsupported.localizedDescription
		_isConnecting = false
		_isStreaming = false
		_stopFlag = nil
		#endif
	}

	private func _stop() {
		_stopFlag?.stop()
		_stopFlag = nil
		_isConnecting = false
		_isStreaming = false
	}

	private func _export() {
		let text = filtered.map { "[\($0.level)] \($0.process)(\($0.pid)): \($0.message)" }.joined(separator: "\n")
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("quill-console.log")
		do {
			try text.write(to: url, atomically: true, encoding: .utf8)
			UIActivityViewController.show(activityItems: [url])
		} catch {
			_error = error.localizedDescription
		}
	}
}

// MARK: - Process & Energy Monitor

private struct ProcessMonitorView: View {
	@ObservedObject private var _cache = DevToolsCache.shared
	@State private var _appsOnly = true
	@State private var _search = ""
	@State private var _isLoading = false
	@State private var _isSampling = false
	@State private var _isWorking = false
	@State private var _message: String?
	@State private var _loadError: String?

	private var visible: [DevRunningProcess] {
		_cache.processes.filter { proc in
			if _appsOnly && !proc.isApplication { return false }
			if _search.isEmpty { return true }
			return proc.name.localizedCaseInsensitiveContains(_search) || String(proc.pid).contains(_search)
		}
	}

	var body: some View {
		NBList(.localized("Processes")) {
			NBSection(.localized("Controls")) {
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
				.disabled(_isSampling || _isWorking || visible.isEmpty)
			} footer: {
				Text(.localized("Swipe left on a process to send SIGTERM or SIGKILL."))
			}

			if let _message {
				Section {
					Text(_message)
						.font(.footnote)
						.foregroundStyle(.secondary)
				}
			}

			if let _loadError, _cache.processes.isEmpty {
				Section {
					QuillEmptyState(title: .localized("Can't Read Processes"), systemImage: "exclamationmark.triangle", message: _loadError) {
						Button(.localized("Try Again")) { Task { await _load() } }
					}
				}
			} else {
				NBSection(.localized("Running"), secondary: visible.isEmpty ? nil : "\(visible.count)") {
					if _isLoading && _cache.processes.isEmpty {
						ProgressView().frame(maxWidth: .infinity)
					} else if visible.isEmpty {
						Text(.localized("No matching processes."))
							.font(.footnote)
							.foregroundStyle(.secondary)
					} else {
						ForEach(visible) { proc in
							VStack(alignment: .leading, spacing: 3) {
								HStack {
									Text(proc.name).foregroundStyle(.primary)
									Spacer()
									Text("PID \(proc.pid)")
										.font(.caption.monospacedDigit())
										.foregroundStyle(.secondary)
								}
								if let sample = _cache.energySamples[proc.pid] {
									Text("Energy: \(DeveloperToolsRules.formatEnergy(sample.total)) (CPU \(DeveloperToolsRules.formatEnergy(sample.cpu)), Net \(DeveloperToolsRules.formatEnergy(sample.networking)))")
										.font(.caption2)
										.foregroundStyle(.orange)
								}
							}
							.swipeActions {
								Button("SIGKILL", role: .destructive) { Task { await _signal(9, pid: proc.pid) } }
									.disabled(_isWorking)
								Button("SIGTERM") { Task { await _signal(15, pid: proc.pid) } }
									.tint(.orange)
									.disabled(_isWorking)
							}
						}
					}
				}
			}
		}
		.task {
			if _cache.processes.isEmpty { await _load() }
		}
		.refreshable { await _load() }
	}

	private func _load() async {
		guard !_isLoading else { return }
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			_cache.processes = try await DevTunnelRunner.run { try JITTunnel().runningProcesses() }
			_loadError = nil
		} catch JITError.pairingRefused {
			_loadError = JITError.pairingRefused.localizedDescription
			PairingHealth.offer()
		} catch {
			await DevTunnelRunner.invalidateDiskImage()
			if _cache.processes.isEmpty {
				_loadError = error.localizedDescription
			} else {
				_message = error.localizedDescription
			}
		}
		#else
		_loadError = JITError.unsupported.localizedDescription
		#endif
	}

	private func _sampleVisible() async {
		guard !_isSampling, !_isWorking else { return }
		_isSampling = true
		defer { _isSampling = false }
		let pids = Array(visible.prefix(20).map(\.pid))
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			let samples = try await DevTunnelRunner.run { try JITTunnel().sampleEnergy(pids: pids) }
			for s in samples { _cache.energySamples[s.pid] = s }
			_message = nil
		} catch {
			await DevTunnelRunner.invalidateDiskImage()
			_message = error.localizedDescription
		}
		#endif
	}

	private func _signal(_ sig: Int32, pid: UInt32) async {
		guard !_isWorking else { return }
		_isWorking = true
		defer { _isWorking = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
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
	@ObservedObject private var _cache = DevToolsCache.shared
	@State private var _isLoading = false
	@State private var _activeReport: String?
	@State private var _isCapturing = false
	@State private var _loadError: String?
	@State private var _failure: String?
	@State private var _confirmDelete: String?

	private var _isWorking: Bool { _activeReport != nil }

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
				.disabled(_isCapturing || _isWorking)
			} footer: {
				Text(.localized("Sysdiagnose captures a full iOS diagnostic archive and can take a few minutes."))
			}

			if let _loadError, _cache.crashReports.isEmpty {
				Section {
					QuillEmptyState(title: .localized("Can't Read Reports"), systemImage: "exclamationmark.triangle", message: _loadError) {
						Button(.localized("Try Again")) { Task { await _load() } }
					}
				}
			} else {
				NBSection(.localized("Device Reports"), secondary: _cache.crashReports.isEmpty ? nil : "\(_cache.crashReports.count)") {
					if _isLoading && _cache.crashReports.isEmpty {
						ProgressView().frame(maxWidth: .infinity)
					} else if _cache.crashReports.isEmpty {
						Text(.localized("No crash reports found on this device."))
							.font(.footnote)
							.foregroundStyle(.secondary)
					} else {
						ForEach(_cache.crashReports, id: \.self) { name in
							Button {
								Task { await _export(name) }
							} label: {
								HStack {
									Label(name, systemImage: "doc.text")
										.foregroundStyle(.primary)
										.lineLimit(1)
										.truncationMode(.middle)
									Spacer()
									if _activeReport == name { ProgressView() }
								}
							}
							.disabled(_isWorking)
							.swipeActions {
								Button(.localized("Delete"), systemImage: "trash", role: .destructive) {
									_confirmDelete = name
								}
							}
						}
					}
				}
			}
		}
		.task {
			if _cache.crashReports.isEmpty { await _load() }
		}
		.refreshable { await _load() }
		.confirmationDialog(
			.localized("Delete this crash report?"),
			isPresented: Binding(get: { _confirmDelete != nil }, set: { if !$0 { _confirmDelete = nil } }),
			titleVisibility: .visible
		) {
			if let name = _confirmDelete {
				Button(.localized("Delete"), role: .destructive) {
					Task { await _delete(name) }
				}
			}
		}
		.alert(.localized("Crash Reports"), isPresented: Binding(get: { _failure != nil }, set: { if !$0 { _failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(_failure ?? "")
		}
	}

	private func _load() async {
		guard !_isLoading else { return }
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			_cache.crashReports = try await DevTunnelRunner.run { try JITTunnel().listCrashReports() }
			_loadError = nil
		} catch JITError.pairingRefused {
			_loadError = JITError.pairingRefused.localizedDescription
			PairingHealth.offer()
		} catch {
			if _cache.crashReports.isEmpty {
				_loadError = error.localizedDescription
			} else {
				_failure = error.localizedDescription
			}
		}
		#else
		_loadError = JITError.unsupported.localizedDescription
		#endif
	}

	private func _export(_ name: String) async {
		guard !_isWorking else { return }
		_activeReport = name
		defer { _activeReport = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			let data = try await DevTunnelRunner.run { try JITTunnel().pullCrashReport(name: name) }
			let url = FileManager.default.temporaryDirectory.appendingPathComponent(URL(fileURLWithPath: name).lastPathComponent)
			try data.write(to: url, options: .atomic)
			UIActivityViewController.show(activityItems: [url])
		} catch {
			_failure = error.localizedDescription
		}
		#endif
	}

	private func _delete(_ name: String) async {
		guard !_isWorking else { return }
		_activeReport = name
		defer { _activeReport = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.run { try JITTunnel().removeCrashReport(name: name) }
			_cache.crashReports.removeAll { $0 == name }
		} catch {
			_failure = error.localizedDescription
		}
		#endif
	}

	private func _captureSysdiagnose() async {
		guard !_isCapturing, !_isWorking else { return }
		_isCapturing = true
		defer { _isCapturing = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			let dir = FileManager.default.temporaryDirectory
			let file = try await DevTunnelRunner.run(timeout: 180) { try JITTunnel().captureSysdiagnose(to: dir) }
			UIActivityViewController.show(activityItems: [file])
		} catch {
			_failure = error.localizedDescription
		}
		#endif
	}
}

// MARK: - Packet Capture

private struct PacketCaptureView: View {
	@State private var _maxPackets = 500
	@State private var _isRecording = false
	@State private var _isConnecting = false
	@State private var _stopFlag: DevStreamStopFlag?
	@State private var _status: String?
	@State private var _failure: String?

	var body: some View {
		NBList(.localized("Packet Capture")) {
			NBSection(.localized("Capture")) {
				Stepper(value: $_maxPackets, in: 50...5000, step: 50) {
					Text(String(format: .localized("Limit: %lld packets"), _maxPackets))
				}
				.disabled(_isRecording || _isConnecting)
				Button {
					if _isRecording { _stopFlag?.stop() } else { _start() }
				} label: {
					HStack {
						Label(
							_isConnecting ? String.localized("Connecting…") : (_isRecording ? String.localized("Stop & Export") : String.localized("Start Capture")),
							systemImage: _isRecording ? "stop.fill" : "record.circle"
						)
						Spacer()
						if _isConnecting { ProgressView() }
					}
				}
				.disabled(_isConnecting)
			} footer: {
				Text(.localized("Records traffic from the paired device via pcapd and exports a standard .pcap file compatible with Wireshark."))
			}
			if let _status {
				NBSection(.localized("Status")) {
					Text(_status)
						.font(.footnote)
						.foregroundStyle(.secondary)
				}
			}
		}
		.onDisappear { _stopFlag?.stop() }
		.alert(.localized("Packet Capture"), isPresented: Binding(get: { _failure != nil }, set: { if !$0 { _failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(_failure ?? "")
		}
	}

	private func _start() {
		guard !_isRecording, !_isConnecting else { return }
		let flag = DevStreamStopFlag()
		_stopFlag = flag
		_isConnecting = true
		_isRecording = true
		_status = .localized("Connecting to device…")
		let limit = _maxPackets
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("quill-capture.pcap")
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		Task {
			do {
				try await DevTunnelRunner.prepare()
				await MainActor.run {
					if _stopFlag === flag {
						_isConnecting = false
						_status = .localized("Capturing packets…")
					}
				}
				guard !flag.isStopped else { return }
				let count = try await DevTunnelRunner.run(timeout: nil) {
					try JITTunnel().capturePackets(to: url, maxPackets: limit, shouldStop: { flag.isStopped })
				}
				if _stopFlag === flag {
					_status = String(format: .localized("Captured %lld packets."), count)
					if count > 0 {
						UIActivityViewController.show(activityItems: [url])
					}
				}
			} catch JITError.pairingRefused {
				PairingHealth.offer()
			} catch {
				if _stopFlag === flag {
					_status = nil
					_failure = error.localizedDescription
				}
			}
			if _stopFlag === flag {
				_isConnecting = false
				_isRecording = false
				_stopFlag = nil
			}
		}
		#else
		_failure = JITError.unsupported.localizedDescription
		_isConnecting = false
		_isRecording = false
		_stopFlag = nil
		#endif
	}
}

// MARK: - Location Simulation

private struct LocationSimulationView: View {
	@ObservedObject private var _cache = DevToolsCache.shared
	@State private var _activeAction: String?
	@State private var _failure: String?

	private var _isWorking: Bool { _activeAction != nil }

	private let _presets: [(String, String, String)] = [
		("Cupertino", "37.3346", "-122.0090"),
		("Tokyo", "35.6762", "139.6503"),
		("London", "51.5072", "-0.1276"),
		("New York", "40.7128", "-74.0060")
	]

	var body: some View {
		NBList(.localized("Location Simulation")) {
			NBSection(.localized("Coordinates")) {
				TextField(.localized("Latitude"), text: $_cache.lastLatitude)
					.keyboardType(.numbersAndPunctuation)
				TextField(.localized("Longitude"), text: $_cache.lastLongitude)
					.keyboardType(.numbersAndPunctuation)
				Button {
					Task { await _set() }
				} label: {
					HStack {
						Label(.localized("Set Simulated Location"), systemImage: "location.fill")
						Spacer()
						if _activeAction == "set" { ProgressView() }
					}
				}
				.disabled(_isWorking)
				Button(role: .destructive) {
					Task { await _clear() }
				} label: {
					HStack {
						Label(.localized("Clear Simulation"), systemImage: "location.slash")
						Spacer()
						if _activeAction == "clear" { ProgressView() }
					}
				}
				.disabled(_isWorking)
			}

			NBSection(.localized("Presets")) {
				ForEach(_presets, id: \.0) { preset in
					Button {
						_cache.lastLatitude = preset.1
						_cache.lastLongitude = preset.2
					} label: {
						HStack {
							Text(preset.0).foregroundStyle(.primary)
							Spacer()
							Text("\(preset.1), \(preset.2)")
								.font(.caption.monospacedDigit())
								.foregroundStyle(.secondary)
						}
					}
				}
			}

			if let status = _cache.lastLocationStatus {
				NBSection(.localized("Status")) {
					Text(status)
						.font(.footnote)
						.foregroundStyle(.secondary)
				}
			}
		}
		.alert(.localized("Location Simulation"), isPresented: Binding(get: { _failure != nil }, set: { if !$0 { _failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(_failure ?? "")
		}
	}

	private func _set() async {
		guard !_isWorking else { return }
		guard let lat = Double(_cache.lastLatitude.trimmingCharacters(in: .whitespaces)),
		      let lon = Double(_cache.lastLongitude.trimmingCharacters(in: .whitespaces)) else {
			_failure = .localized("Enter valid decimal latitude and longitude.")
			return
		}
		_activeAction = "set"
		defer { _activeAction = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			try await DevTunnelRunner.run { try JITTunnel().setSimulatedLocation(latitude: lat, longitude: lon) }
			_cache.lastLocationStatus = "Simulated location set to \(lat), \(lon)."
		} catch JITError.pairingRefused {
			PairingHealth.offer()
		} catch {
			await DevTunnelRunner.invalidateDiskImage()
			_failure = error.localizedDescription
		}
		#else
		_failure = JITError.unsupported.localizedDescription
		#endif
	}

	private func _clear() async {
		guard !_isWorking else { return }
		_activeAction = "clear"
		defer { _activeAction = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			try await DevTunnelRunner.run { try JITTunnel().clearSimulatedLocation() }
			_cache.lastLocationStatus = .localized("Simulated location cleared.")
		} catch JITError.pairingRefused {
			PairingHealth.offer()
		} catch {
			await DevTunnelRunner.invalidateDiskImage()
			_failure = error.localizedDescription
		}
		#else
		_failure = JITError.unsupported.localizedDescription
		#endif
	}
}

// MARK: - Condition Inducer

private struct ConditionInducerView: View {
	@ObservedObject private var _cache = DevToolsCache.shared
	@State private var _isLoading = false
	@State private var _activeAction: String?
	@State private var _loadError: String?
	@State private var _status: String?
	@State private var _failure: String?

	private var _isWorking: Bool { _activeAction != nil }

	var body: some View {
		NBList(.localized("Network & Conditions")) {
			Section {
				Button(role: .destructive) {
					Task { await _disable() }
				} label: {
					HStack {
						Label(.localized("Disable Active Condition"), systemImage: "xmark.circle")
						Spacer()
						if _activeAction == "disable" { ProgressView() }
					}
				}
				.disabled(_isWorking)
			}

			if let _status {
				Section {
					Text(_status)
						.font(.footnote)
						.foregroundStyle(.secondary)
				}
			}

			if _isLoading && _cache.conditionGroups.isEmpty {
				ProgressView().frame(maxWidth: .infinity)
			} else if let _loadError, _cache.conditionGroups.isEmpty {
				Section {
					QuillEmptyState(title: .localized("Can't Load Conditions"), systemImage: "exclamationmark.triangle", message: _loadError) {
						Button(.localized("Try Again")) { Task { await _load() } }
					}
				}
			} else {
				ForEach(_cache.conditionGroups) { group in
					NBSection(group.identifier) {
						ForEach(group.profiles) { profile in
							Button {
								Task { await _enable(group: group.identifier, profile: profile.identifier) }
							} label: {
								HStack {
									VStack(alignment: .leading, spacing: 2) {
										Text(profile.identifier).foregroundStyle(.primary)
										Text(profile.description)
											.font(.caption)
											.foregroundStyle(.secondary)
									}
									Spacer()
									if _activeAction == profile.identifier {
										ProgressView()
									} else if _cache.activeCondition == profile.identifier {
										Image(systemName: "checkmark").foregroundStyle(.tint)
									}
								}
							}
							.disabled(_isWorking)
						}
					}
				}
			}
		}
		.task {
			if _cache.conditionGroups.isEmpty { await _load() }
		}
		.refreshable { await _load() }
		.alert(.localized("Conditions"), isPresented: Binding(get: { _failure != nil }, set: { if !$0 { _failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(_failure ?? "")
		}
	}

	private func _load() async {
		guard !_isLoading else { return }
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			_cache.conditionGroups = try await DevTunnelRunner.run { try JITTunnel().availableConditions() }
			_loadError = nil
		} catch JITError.pairingRefused {
			_loadError = JITError.pairingRefused.localizedDescription
			PairingHealth.offer()
		} catch {
			await DevTunnelRunner.invalidateDiskImage()
			if _cache.conditionGroups.isEmpty {
				_loadError = error.localizedDescription
			} else {
				_failure = error.localizedDescription
			}
		}
		#else
		_loadError = JITError.unsupported.localizedDescription
		#endif
	}

	private func _enable(group: String, profile: String) async {
		guard !_isWorking else { return }
		_activeAction = profile
		defer { _activeAction = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			try await DevTunnelRunner.run { try JITTunnel().enableCondition(groupIdentifier: group, profileIdentifier: profile) }
			_cache.activeCondition = profile
			_status = "Enabled \(profile)."
		} catch {
			await DevTunnelRunner.invalidateDiskImage()
			_failure = error.localizedDescription
		}
		#endif
	}

	private func _disable() async {
		guard !_isWorking else { return }
		_activeAction = "disable"
		defer { _activeAction = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			try await DevTunnelRunner.run { try JITTunnel().disableCondition() }
			_cache.activeCondition = nil
			_status = .localized("Condition disabled.")
		} catch {
			await DevTunnelRunner.invalidateDiskImage()
			_failure = error.localizedDescription
		}
		#endif
	}
}

// MARK: - Diagnostics & Screenshot

private struct DeviceDiagnosticsView: View {
	@ObservedObject private var _cache = DevToolsCache.shared
	@State private var _isLoading = false
	@State private var _activeAction: String?
	@State private var _loadError: String?
	@State private var _status: String?
	@State private var _failure: String?
	@State private var _confirmRestart = false

	private var _isWorking: Bool { _activeAction != nil }

	var body: some View {
		NBList(.localized("Diagnostics")) {
			NBSection(.localized("Actions")) {
				Button {
					Task { await _screenshot() }
				} label: {
					HStack {
						Label(.localized("Take Screenshot"), systemImage: "camera")
						Spacer()
						if _activeAction == "screenshot" { ProgressView() }
					}
				}
				Button {
					Task { await _revealDevMode() }
				} label: {
					HStack {
						Label(.localized("Reveal Developer Mode"), systemImage: "eye")
						Spacer()
						if _activeAction == "reveal" { ProgressView() }
					}
				}
				Button {
					Task { await _enableDevMode() }
				} label: {
					HStack {
						Label(.localized("Enable Developer Mode"), systemImage: "hammer")
						Spacer()
						if _activeAction == "enable" { ProgressView() }
					}
				}
				Button(role: .destructive) {
					_confirmRestart = true
				} label: {
					HStack {
						Label(.localized("Restart Device"), systemImage: "arrow.clockwise")
						Spacer()
						if _activeAction == "restart" { ProgressView() }
					}
				}
			}
			.disabled(_isWorking)

			if let _status {
				Section {
					Text(_status)
						.font(.footnote)
						.foregroundStyle(.secondary)
				}
			}

			if _isLoading && _cache.deviceSummary == nil {
				ProgressView().frame(maxWidth: .infinity)
			} else if let _loadError, _cache.deviceSummary == nil {
				Section {
					QuillEmptyState(title: .localized("Can't Read Diagnostics"), systemImage: "exclamationmark.triangle", message: _loadError) {
						Button(.localized("Try Again")) { Task { await _load() } }
					}
				}
			} else if let summary = _cache.deviceSummary {
				if let kernel = summary.kernelName {
					NBSection(.localized("Kernel")) {
						Text(kernel)
							.font(.caption.monospaced())
							.textSelection(.enabled)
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
		.task {
			if _cache.deviceSummary == nil { await _load() }
		}
		.refreshable { await _load() }
		.confirmationDialog(.localized("Restart this device now?"), isPresented: $_confirmRestart, titleVisibility: .visible) {
			Button(.localized("Restart"), role: .destructive) {
				Task { await _restart() }
			}
		}
		.alert(.localized("Diagnostics"), isPresented: Binding(get: { _failure != nil }, set: { if !$0 { _failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(_failure ?? "")
		}
	}

	private func _load() async {
		guard !_isLoading else { return }
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			_cache.deviceSummary = try await DevTunnelRunner.run { try JITTunnel().deviceSummary() }
			_loadError = nil
		} catch JITError.pairingRefused {
			_loadError = JITError.pairingRefused.localizedDescription
			PairingHealth.offer()
		} catch {
			if _cache.deviceSummary == nil {
				_loadError = error.localizedDescription
			} else {
				_failure = error.localizedDescription
			}
		}
		#else
		_loadError = JITError.unsupported.localizedDescription
		#endif
	}

	private func _screenshot() async {
		guard !_isWorking else { return }
		_activeAction = "screenshot"
		defer { _activeAction = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.ensureDiskImageMounted()
			let data = try await DevTunnelRunner.run { try JITTunnel().takeScreenshot() }
			let url = FileManager.default.temporaryDirectory.appendingPathComponent("quill-screenshot.png")
			try data.write(to: url, options: .atomic)
			UIActivityViewController.show(activityItems: [url])
		} catch {
			await DevTunnelRunner.invalidateDiskImage()
			_failure = error.localizedDescription
		}
		#endif
	}

	private func _revealDevMode() async {
		guard !_isWorking else { return }
		_activeAction = "reveal"
		defer { _activeAction = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.run { try JITTunnel().revealDeveloperMode() }
			_status = .localized("Developer Mode revealed in Settings → Privacy & Security.")
		} catch {
			_failure = error.localizedDescription
		}
		#endif
	}

	private func _enableDevMode() async {
		guard !_isWorking else { return }
		_activeAction = "enable"
		defer { _activeAction = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.run { try JITTunnel().enableDeveloperMode() }
			_status = .localized("Requested Developer Mode enable. Follow the prompt on device.")
		} catch {
			_failure = error.localizedDescription
		}
		#endif
	}

	private func _restart() async {
		guard !_isWorking else { return }
		_activeAction = "restart"
		defer { _activeAction = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			try await DevTunnelRunner.run { try JITTunnel().restartDevice() }
		} catch {
			_failure = error.localizedDescription
		}
		#endif
	}
}

// MARK: - Container File Browser

private struct ContainerBrowserAppsView: View {
	@ObservedObject private var _cache = DevToolsCache.shared
	@State private var _isLoading = false
	@State private var _error: String?

	var body: some View {
		NBList(.localized("Container Browser")) {
			if _isLoading && _cache.containerApps.isEmpty {
				ProgressView().frame(maxWidth: .infinity)
			} else if let _error, _cache.containerApps.isEmpty {
				Section {
					QuillEmptyState(title: .localized("Can't Read Your Apps"), systemImage: "exclamationmark.triangle", message: _error) {
						Button(.localized("Try Again")) { Task { await _load() } }
					}
				}
			} else if _cache.containerApps.isEmpty {
				Section {
					QuillEmptyState(title: .localized("No Apps"), systemImage: "square.dashed", message: .localized("None of your installed apps let their files be read.")) {
						EmptyView()
					}
				}
			} else {
				Section {
					ForEach(_cache.containerApps, id: \.bundleID) { app in
						NavigationLink(destination: ContainerDirectoryView(app: app, path: "")) {
							VStack(alignment: .leading, spacing: 2) {
								Text(app.name)
								Text(app.access == .full ? String.localized("Documents and settings") : String.localized("Documents only"))
									.font(.footnote)
									.foregroundStyle(.secondary)
							}
						}
					}
				}
			}
		}
		.task {
			if _cache.containerApps.isEmpty { await _load() }
		}
		.refreshable { await _load() }
	}

	private func _load() async {
		guard !_isLoading else { return }
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			_cache.containerApps = try await DevTunnelRunner.run { try JITTunnel().appDataApps() }
			_error = nil
		} catch JITError.pairingRefused {
			_error = JITError.pairingRefused.localizedDescription
			PairingHealth.offer()
		} catch {
			if _cache.containerApps.isEmpty { _error = error.localizedDescription }
		}
		#else
		_error = JITError.unsupported.localizedDescription
		#endif
	}
}

private struct ContainerDirectoryView: View {
	let app: AppDataApp
	let path: String

	@ObservedObject private var _cache = DevToolsCache.shared
	@State private var _entries: [DevContainerEntry] = []
	@State private var _isLoading = false
	@State private var _activeFile: String?
	@State private var _error: String?
	@State private var _failure: String?
	@State private var _renameTarget: DevContainerEntry?
	@State private var _deleteTarget: DevContainerEntry?
	@State private var _newName = ""

	private var _cacheKey: String { "\(app.bundleID):\(path)" }
	private var _isWorking: Bool { _activeFile != nil }

	var body: some View {
		NBList(path.isEmpty ? app.name : URL(fileURLWithPath: path).lastPathComponent) {
			if _isLoading && _entries.isEmpty {
				ProgressView().frame(maxWidth: .infinity)
			} else if let _error, _entries.isEmpty {
				Section {
					QuillEmptyState(title: .localized("Can't Open Folder"), systemImage: "exclamationmark.triangle", message: _error) {
						Button(.localized("Try Again")) { Task { await _load() } }
					}
				}
			} else if _entries.isEmpty {
				Section {
					Text(.localized("This folder is empty."))
						.font(.footnote)
						.foregroundStyle(.secondary)
				}
			} else {
				Section {
					ForEach(_entries) { entry in
						let full = path.isEmpty ? entry.name : "\(path)/\(entry.name)"
						Group {
							if entry.isDirectory {
								NavigationLink(destination: ContainerDirectoryView(app: app, path: full)) {
									Label(entry.name, systemImage: "folder")
								}
							} else {
								Button {
									Task { await _export(full, name: entry.name) }
								} label: {
									HStack {
										Label(entry.name, systemImage: "doc")
											.foregroundStyle(.primary)
										Spacer()
										if _activeFile == entry.name {
											ProgressView()
										} else {
											Text(DeveloperToolsRules.formatByteCount(entry.size))
												.font(.caption)
												.foregroundStyle(.secondary)
										}
									}
								}
								.disabled(_isWorking)
							}
						}
						.swipeActions {
							Button(.localized("Delete"), systemImage: "trash", role: .destructive) {
								_deleteTarget = entry
							}
							Button(.localized("Rename"), systemImage: "pencil") {
								_newName = entry.name
								_renameTarget = entry
							}
							.tint(.blue)
						}
					}
				}
			}
		}
		.task {
			if let cached = _cache.containerEntries[_cacheKey] {
				_entries = cached
			} else {
				await _load()
			}
		}
		.refreshable { await _load() }
		.alert(.localized("Rename"), isPresented: Binding(get: { _renameTarget != nil }, set: { if !$0 { _renameTarget = nil } })) {
			TextField(.localized("New Name"), text: $_newName)
			Button(.localized("Cancel"), role: .cancel) {}
			Button(.localized("Save")) {
				if let target = _renameTarget { Task { await _rename(target) } }
			}
		}
		.confirmationDialog(
			.localized("Delete this item?"),
			isPresented: Binding(get: { _deleteTarget != nil }, set: { if !$0 { _deleteTarget = nil } }),
			titleVisibility: .visible
		) {
			if let target = _deleteTarget {
				Button(.localized("Delete"), role: .destructive) {
					let full = path.isEmpty ? target.name : "\(path)/\(target.name)"
					Task { await _delete(full, name: target.name) }
				}
			}
		}
		.alert(.localized("Container Browser"), isPresented: Binding(get: { _failure != nil }, set: { if !$0 { _failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(_failure ?? "")
		}
	}

	private func _load() async {
		guard !_isLoading else { return }
		_isLoading = true
		defer { _isLoading = false }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			let bundleID = app.bundleID
			let access = app.access
			let dir = path
			let loaded = try await DevTunnelRunner.run {
				let tunnel = try JITTunnel()
				let files = try tunnel.appFiles(of: bundleID, access: access)
				let names = try files.list(dir)
				let fetchInfo = names.count <= 60
				return names.compactMap { name -> DevContainerEntry? in
					let full = dir.isEmpty ? name : "\(dir)/\(name)"
					let info = fetchInfo ? (try? files.info(full)) : nil
					return DevContainerEntry(name: name, isDirectory: info?.isDirectory ?? false, size: info?.size ?? 0)
				}.sorted {
					if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
					return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
				}
			}
			_entries = loaded
			_cache.containerEntries[_cacheKey] = loaded
			_error = nil
		} catch JITError.pairingRefused {
			_error = JITError.pairingRefused.localizedDescription
			PairingHealth.offer()
		} catch {
			if _entries.isEmpty {
				_error = error.localizedDescription
			} else {
				_failure = error.localizedDescription
			}
		}
		#else
		_error = JITError.unsupported.localizedDescription
		#endif
	}

	private func _export(_ full: String, name: String) async {
		guard !_isWorking else { return }
		_activeFile = name
		defer { _activeFile = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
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
			_failure = error.localizedDescription
		}
		#endif
	}

	private func _delete(_ full: String, name: String) async {
		guard !_isWorking else { return }
		_activeFile = name
		defer { _activeFile = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			let bundleID = app.bundleID
			let access = app.access
			try await DevTunnelRunner.run {
				let tunnel = try JITTunnel()
				let files = try tunnel.appFiles(of: bundleID, access: access)
				try files.remove(full)
			}
			_entries.removeAll { $0.name == name }
			_cache.containerEntries[_cacheKey] = _entries
		} catch {
			_failure = error.localizedDescription
		}
		#endif
	}

	private func _rename(_ target: DevContainerEntry) async {
		guard !_isWorking else { return }
		let trimmed = _newName.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.isEmpty, trimmed != target.name else { return }
		let oldFull = path.isEmpty ? target.name : "\(path)/\(target.name)"
		let newFull = path.isEmpty ? trimmed : "\(path)/\(trimmed)"
		_activeFile = target.name
		defer { _activeFile = nil }
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		do {
			try await DevTunnelRunner.prepare()
			let bundleID = app.bundleID
			let access = app.access
			try await DevTunnelRunner.run {
				let tunnel = try JITTunnel()
				let files = try tunnel.appFiles(of: bundleID, access: access)
				try files.rename(from: oldFull, to: newFull)
			}
			await _load()
		} catch {
			_failure = error.localizedDescription
		}
		#endif
	}
}
