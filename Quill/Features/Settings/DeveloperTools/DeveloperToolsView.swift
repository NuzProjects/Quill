import SwiftUI
import NimbleViews
import NimbleExtensions

/// Settings > Advanced > Developer Tools: what you'd otherwise need Xcode and a Mac for.
struct DeveloperToolsView: View {
	var body: some View {
		#if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
		_Unsupported()
		#else
		if JITAvailability.isSupported { _Tools() } else { _Unsupported() }
		#endif
	}
}

private struct _Unsupported: View {
	var body: some View {
		NBList(.localized("Developer Tools")) {
			Section {
				QuillEmptyState(
					title: .localized("Not Available Here"),
					systemImage: "hammer",
					message: .localized("Developer Tools need iOS 17.4 or later on an iPhone or iPad.")
				) { EmptyView() }
			}
		}
	}
}

#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
private struct _Tools: View {
	@ObservedObject private var _simulator = DevSimulator.shared

	var body: some View {
		NBList(.localized("Developer Tools")) {
			NBSection(.localized("Apps")) {
				_row(.localized("Launch App"), "play") { LaunchAppView() }
				_row(.localized("App Files"), "folder") { AppFilesView() }
				_row(.localized("Processes"), "cpu") { ProcessesView() }
			}

			NBSection(.localized("Logs")) {
				_row(.localized("Live Console"), "text.alignleft") { LiveConsoleView() }
				_row(.localized("Crash Reports"), "exclamationmark.triangle") { CrashReportsView() }
				_row(.localized("Packet Capture"), "network") { PacketCaptureView() }
			}

			NBSection(.localized("Simulate")) {
				_row(.localized("Location"), "location", isOn: _simulator.coordinate != nil) { LocationSimulationView() }
				_row(.localized("Network & Temperature"), "thermometer.medium", isOn: _simulator.condition != nil) { ConditionsView() }
			}

			NBSection(.localized("Device")) {
				_row(.localized("Device Info"), "iphone") { DeviceInfoView() }
			} footer: {
				Text(.localized("Uses your pairing file and VPN. Set them up in Settings → Installation → Setup."))
			}
		}
	}

	private func _row<Destination: View>(
		_ title: String, _ systemImage: String, isOn: Bool = false, @ViewBuilder destination: @escaping () -> Destination
	) -> some View {
		NavigationLink {
			destination()
		} label: {
			HStack {
				Label(title, systemImage: systemImage)
				if isOn {
					Spacer()
					Text(.localized("On")).foregroundStyle(.secondary)
				}
			}
		}
	}
}
#endif
