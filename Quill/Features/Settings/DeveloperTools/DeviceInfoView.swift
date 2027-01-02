#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import SwiftUI
import NimbleViews
import NimbleExtensions

struct DeviceInfoView: View {
	private enum Restart: Identifiable {
		case plain, developerMode
		var id: Self { self }
	}

	@ObservedObject private var _cache = DevToolsCache.shared
	@StateObject private var _loader = DevToolLoader()
	@StateObject private var _action = DevToolAction()
	@State private var _confirming: Restart?

	var body: some View {
		NBList(.localized("Device Info")) {
			if let info = _cache.deviceInfo {
				Section {
					_value(.localized("Model"), info.model)
					_value(.localized("Hardware"), info.hardware)
					_value(.localized("iOS Version"), info.version)
					_value(.localized("Build"), info.build)
					_value(.localized("Processor"), info.architecture)
				}
				if info.battery != .init() {
					NBSection(.localized("Battery")) {
						_value(.localized("Maximum Capacity"), info.battery.health.map { "\($0)%" })
						_value(.localized("Charge Cycles"), info.battery.cycles.map { String($0) })
						_value(.localized("Temperature"), info.battery.temperature.map {
							Measurement(value: $0.rounded(), unit: UnitTemperature.celsius).formatted(.measurement(width: .abbreviated))
						})
					}
				}
				DevToolNote(text: _loader.error)
			} else {
				DevToolPlaceholder(
					loader: _loader, emptyTitle: .localized("No Details"), emptyImage: "iphone",
					emptyMessage: .localized("The device didn't share any details."), retry: _load
				)
			}

			Section {
				DevToolButton(.localized("Take Screenshot"), systemImage: "camera", id: "screenshot", action: _action, perform: _screenshot)
				DevToolButton(.localized("Show Developer Mode in Settings"), systemImage: "eye", id: "reveal", action: _action, perform: _reveal)
				DevToolButton(.localized("Turn On Developer Mode"), systemImage: "hammer", id: "developerMode", action: _action) {
					_confirming = .developerMode
				}
				DevToolButton(.localized("Restart"), systemImage: "arrow.clockwise", role: .destructive, id: "restart", action: _action) {
					_confirming = .plain
				}
			}
			DevToolNote(text: _action.message)
		}
		.task { await _load() }
		.refreshable { await _load() }
		.devToolFailure(_action)
		.alert(
			.localized("Restart Your Device?"),
			isPresented: Binding(get: { _confirming != nil }, set: { if !$0 { _confirming = nil } }),
			presenting: _confirming
		) { kind in
			Button(.localized("Restart"), role: .destructive) { _restart(kind) }
			Button(.localized("Cancel"), role: .cancel) {}
		} message: { kind in
			switch kind {
			case .plain: Text(.localized("It restarts right away."))
			case .developerMode: Text(.localized("Turning on Developer Mode restarts your device. If it has a passcode, iOS only allows this from Settings → Privacy & Security."))
			}
		}
	}

	@ViewBuilder
	private func _value(_ title: String, _ value: String?) -> some View {
		if let value { LabeledContent(title, value: value) }
	}

	private func _load() async {
		await _loader.load {
			_cache.deviceInfo = try await DevTunnelRunner.perform { try $0.deviceInfo() }
		}
	}

	private func _screenshot() {
		_action.run("screenshot") {
			let data = try await DevTunnelRunner.perform(needsDiskImage: true) { try $0.takeScreenshot() }
			let url = try DevExport.newFile(named: "screenshot.png")
			try data.write(to: url, options: .atomic)
			UIActivityViewController.show(activityItems: [url])
			return nil
		}
	}

	private func _reveal() {
		_action.run("reveal") {
			try await DevTunnelRunner.perform { try $0.revealDeveloperMode() }
			return .localized("Developer Mode is now in Settings → Privacy & Security.")
		}
	}

	private func _restart(_ kind: Restart) {
		_action.run(kind == .plain ? "restart" : "developerMode") {
			try await DevTunnelRunner.perform {
				if kind == .plain { try $0.restartDevice() } else { try $0.enableDeveloperMode() }
			}
			return .localized("Your device is restarting.")
		}
	}
}

#endif
