import SwiftUI
import NimbleViews

/// Walks through making the pairing file on this device, then points to the VPN if it's still needed.
struct OnDevicePairingView: View {
	let close: () -> Void

	@ObservedObject private var _pairing = OnDevicePairing.shared
	@Environment(\.scenePhase) private var _scenePhase
	@State private var _needsVPN = false

	var body: some View {
		ScrollView {
			_content
				.controlSize(.large)
				.padding(.top, 24)
		}
		.navigationTitle(.localized("Pairing"))
		.navigationBarTitleDisplayMode(.inline)
		.toolbar {
			ToolbarItem(placement: .topBarTrailing) {
				Button(action: close) { Image(systemName: "xmark") }
					.accessibilityLabel(Text(.localized("Close")))
			}
		}
		.onAppear { _pairing.checkNetwork() }
		.onChange(of: _scenePhase) { phase in
			// Wi-Fi is usually switched on outside Quill.
			if phase == .active { _pairing.checkNetwork() }
		}
		.task(id: _pairing.phase) {
			guard _pairing.phase == .done else { return }
			_needsVPN = await Task.detached { !VPNConnector.isTunnelUp() }.value
		}
	}

	@ViewBuilder
	private var _content: some View {
		switch _pairing.phase {
		case .idle:
			QuillEmptyState(
				title: .localized("Pair Without a Computer"),
				systemImage: "iphone",
				message: _pairing.isOffNetwork
					? .localized("You're not on Wi-Fi. You can still try, but iOS may not pair without it. Any Wi-Fi works, even with no internet.")
					: .localized("Quill makes the pairing file right here. Allow Local Network and notifications if iOS asks.")
			) {
				_mainButton(.localized("Start Pairing")) { Task { await _pairing.start() } }
			}
		case .waiting:
			QuillEmptyState(
				title: .localized("Pick Quill in Settings"),
				systemImage: "gearshape",
				message: _pairing.isOffNetwork
					? .localized("Leave Quill open in the background. If Settings doesn't show Quill, join Wi-Fi and start again.")
					: .localized("Leave Quill open in the background while you do this.")
			) {
				VStack(alignment: .leading, spacing: 14) {
					_step(1, .localized("Open Settings → Privacy & Security → Developer Mode"))
					_step(2, .localized("Scroll down and tap Pair with Quill"))
					_step(3, .localized("Type the code from Quill's notification"))
				}
				.padding(.bottom, 16)
				_mainButton(.localized("Open Settings"), action: _openSettings)
			}
		case .code(let code):
			QuillEmptyState(
				title: PairingRules.spaced(code),
				systemImage: "lock",
				message: .localized("Go back to Settings and type this code.")
			) {
				EmptyView()
			}
		case .done:
			QuillEmptyState(
				title: .localized("Your Device Is Paired"),
				systemImage: "checkmark.circle",
				message: _needsVPN
					? .localized("One step left: turn on a VPN that connects back to this device. The free WireGuard app does it.")
					: .localized("Quill can now talk to this device.")
			) {
				if _needsVPN {
					NavigationLink {
						WireGuardSetupView()
					} label: {
						_label(.localized("Set Up WireGuard"))
					}
					.buttonStyle(.borderedProminent)
					.frame(maxWidth: 320)
				} else {
					_mainButton(.localized("Done"), action: close)
				}
			}
		case .failed(let reason):
			QuillEmptyState(
				title: .localized("Pairing Didn't Work"),
				systemImage: "exclamationmark.triangle",
				message: reason
			) {
				_mainButton(.localized("Try Again")) { Task { await _pairing.start() } }
			}
		}
	}

	private func _step(_ number: Int, _ text: String) -> some View {
		HStack(alignment: .firstTextBaseline, spacing: 10) {
			Text(verbatim: "\(number).")
				.foregroundStyle(.secondary)
			Text(text)
				.fixedSize(horizontal: false, vertical: true)
		}
		.font(.callout)
	}

	private func _mainButton(_ title: String, action: @escaping () -> Void) -> some View {
		Button(action: action) { _label(title) }
			.buttonStyle(.borderedProminent)
			.frame(maxWidth: 320)
	}

	private func _label(_ title: String) -> some View {
		Text(title)
			.fontWeight(.semibold)
			.frame(maxWidth: .infinity)
	}

	/// Tries for the Developer Mode page. iOS may only open Settings itself, which is why the
	/// steps spell out the way there.
	private func _openSettings() {
		guard let page = URL(string: "App-prefs:Privacy&path=DEVELOPER_MODE") else { return }
		UIApplication.shared.open(page) { opened in
			guard !opened, let own = URL(string: UIApplication.openSettingsURLString) else { return }
			UIApplication.shared.open(own)
		}
	}
}

extension View {
	/// Pairing on this device, as a sheet. `onFinish` runs when it closes, paired or not.
	func onDevicePairing(isPresented: Binding<Bool>, onFinish: @escaping () -> Void) -> some View {
		sheet(isPresented: isPresented, onDismiss: {
			OnDevicePairing.shared.stop()
			onFinish()
		}) {
			NavigationView {
				OnDevicePairingView { isPresented.wrappedValue = false }
			}
			.navigationViewStyle(.stack)
		}
	}
}
