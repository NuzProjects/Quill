#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import SwiftUI
import NimbleViews
import NimbleExtensions

/// Opens an app, or a test runner, with launch arguments and environment variables.
struct LaunchAppView: View {
	/// The picker's choice for typing an ID by hand.
	private static let _other = ""

	@ObservedObject private var _presets = SigningPresets.shared
	@ObservedObject private var _cache = DevToolsCache.shared
	@StateObject private var _loader = DevToolLoader()
	@StateObject private var _action = DevToolAction()

	@State private var _picked = ""
	@State private var _typedID = ""
	@State private var _arguments = ""
	@State private var _environment = ""
	@State private var _restarts = true
	@State private var _removesMemoryLimit = false
	@State private var _startsPaused = false

	private var _bundleID: String {
		(_picked == Self._other ? _typedID : _picked).trimmingCharacters(in: .whitespacesAndNewlines)
	}

	var body: some View {
		NBList(.localized("Launch App")) {
			Section {
				Picker(.localized("App"), selection: $_picked) {
					ForEach(_cache.apps) { Text($0.name).tag($0.bundleID) }
					Text(.localized("Other")).tag(Self._other)
				}
				if _picked == Self._other, !_loader.isLoading || !_cache.apps.isEmpty {
					TextField("com.example.app", text: $_typedID).devToolInput()
				}
				if _loader.isLoading, _cache.apps.isEmpty {
					HStack(spacing: 10) {
						ProgressView()
						Text(.localized("Loading your apps…")).foregroundStyle(.secondary)
					}
				}
			} footer: {
				if let error = _loader.error, _cache.apps.isEmpty {
					Text(error)
				} else {
					Text(.localized("Apps have to be signed with an Apple ID or a development certificate. Test runners work too."))
				}
			}

			NBSection(.localized("Arguments")) {
				TextField("-FIRDebugEnabled", text: $_arguments, axis: .vertical)
					.devToolInput()
					.font(.system(.body, design: .monospaced))
			}

			NBSection(.localized("Environment")) {
				TextField("KEY=VALUE", text: $_environment, axis: .vertical)
					.devToolInput()
					.font(.system(.body, design: .monospaced))
					.lineLimit(2...10)
			} footer: {
				Text(.localized("One per line. Arguments and environment are remembered for each app."))
			}

			Section {
				Toggle(.localized("Close It First If It's Open"), isOn: $_restarts)
				Toggle(.localized("Remove Memory Limit"), isOn: $_removesMemoryLimit)
				Toggle(.localized("Start Paused"), isOn: $_startsPaused)
			} footer: {
				Text(.localized("A paused app waits for a debugger and looks frozen until one connects."))
			}

			Section {
				DevToolButton(.localized("Launch"), systemImage: "play.fill", id: "launch", action: _action, perform: _launch)
					.disabled(_bundleID.isEmpty)
			}
			DevToolNote(text: _action.message)
		}
		.onChange(of: _picked) { _ in _loadSaved() }
		.task { await _load() }
		.refreshable { await _load() }
		.devToolFailure(_action)
	}

	private func _loadSaved() {
		guard _picked != Self._other else { return }
		let saved = _presets.launchConfig(for: _picked)
		_arguments = saved.arguments
		_environment = saved.environment
	}

	private func _load() async {
		_pickFirst()
		await _loader.load {
			_cache.apps = try await DevTunnelRunner.perform(timeout: 40) { try $0.developerApps() }
		}
		// The picked app may have been deleted since.
		if _picked != Self._other, !_cache.apps.contains(where: { $0.bundleID == _picked }) { _picked = Self._other }
		_pickFirst()
	}

	private func _pickFirst() {
		guard _picked == Self._other, _typedID.isEmpty, _arguments.isEmpty, _environment.isEmpty else { return }
		if let app = _cache.apps.first(where: \.isDebuggable) { _picked = app.bundleID }
	}

	private func _launch() {
		let id = _bundleID
		_presets.saveLaunchConfig(.init(arguments: _arguments, environment: _environment), for: id)
		let arguments = DeveloperToolsRules.parseArguments(_arguments)
		let environment = DeveloperToolsRules.parseEnvironment(_environment)
		let (restarts, removesMemoryLimit, startsPaused) = (_restarts, _removesMemoryLimit, _startsPaused)
		_action.run("launch") {
			// The app opening sends Quill to the background before the device has answered.
			let time = DevBackgroundTime()
			defer { time.end() }
			let pid = try await DevTunnelRunner.perform(needsDiskImage: true) {
				try $0.launchApp(
					bundleID: id, arguments: arguments, environment: environment,
					startSuspended: startsPaused, killExisting: restarts, disableMemoryLimit: removesMemoryLimit
				)
			}
			return .localized("Launched. Its process ID is %@.", arguments: String(pid))
		}
	}
}

#endif
