import SwiftUI
import NimbleViews

/// Walks through making the pairing file on this device, then points to the VPN if it's still needed.
struct OnDevicePairingView: View {
	let close: () -> Void

	@ObservedObject private var _pairing = OnDevicePairing.shared
	@State private var _needsVPN = false
	@Environment(\.accessibilityReduceMotion) private var _reduceMotion

	var body: some View {
		ScrollView {
			// The outgoing and incoming steps overlap while they trade places.
			ZStack(alignment: .top) {
				_content
					.frame(maxWidth: .infinity)
					.id(_step)
					.transition(_transition)
			}
			.controlSize(.large)
			.padding(.top, 24)
			.animation(.easeInOut(duration: 0.35), value: _step)
		}
		.navigationTitle(.localized("Pairing"))
		.navigationBarTitleDisplayMode(.inline)
		.toolbar {
			ToolbarItem(placement: .topBarTrailing) {
				Button(action: close) { Image(systemName: "xmark") }
					.accessibilityLabel(Text(.localized("Close")))
			}
		}
		.task {
			// Joining Wi-Fi takes a moment and usually happens outside Quill, so keep looking.
			while !Task.isCancelled {
				_pairing.checkNetwork()
				try? await Task.sleep(nanoseconds: 1_500_000_000)
			}
		}
		.task(id: _pairing.phase) {
			guard _pairing.phase == .done else { return }
			_needsVPN = await Task.detached { !VPNConnector.isTunnelUp() }.value
		}
	}

	private enum Step {
		case joinWiFi, start, settings, code, done, failed
	}

	private var _step: Step {
		switch _pairing.phase {
		case .idle: return _pairing.isOffWiFi ? .joinWiFi : .start
		case .waiting: return .settings
		case .code: return .code
		case .done: return .done
		case .failed: return .failed
		}
	}

	private var _transition: AnyTransition {
		guard !_reduceMotion else { return .opacity }
		return .asymmetric(
			insertion: .offset(x: 60).combined(with: .opacity),
			removal: .offset(x: -60).combined(with: .opacity)
		)
	}

	@ViewBuilder
	private var _content: some View {
		switch _pairing.phase {
		case .idle:
			if _pairing.isOffWiFi {
				QuillEmptyState(
					title: .localized("Join Wi-Fi to Pair"),
					systemImage: "wifi",
					message: .localized("iOS only finds Quill over Wi-Fi. Any network works, even one with no internet, and you can leave it once you're paired.")
				) {
					_mainButton(.localized("Open Settings")) { _openSettings() }
				}
			} else {
				QuillEmptyState(
					title: .localized("Pair Without a Computer"),
					systemImage: "iphone",
					message: .localized("Quill makes the pairing file right here. Tap Allow if iOS asks.")
				) {
					_mainButton(.localized("Start Pairing")) { Task { await _pairing.start() } }
				}
			}
		case .waiting:
			QuillEmptyState(
				title: .localized("Pick Quill in Settings"),
				systemImage: "gearshape",
				message: .localized("Leave Quill open in the background and stay on Wi-Fi while you do this.")
			) {
				VStack(alignment: .leading, spacing: 14) {
					_instruction(1, .localized("In Settings, scroll to Privacy & Security → Developer Mode"))
					_instruction(2, .localized("Scroll down and tap Pair with Quill"))
					_instruction(3, .localized("Type the code from Quill's notification"))
				}
				.padding(.bottom, 16)
				_mainButton(.localized("Open Settings")) { _openSettings() }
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

	private func _instruction(_ number: Int, _ text: String) -> some View {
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

	/// Opens the first page of Settings. No link reaches Developer Mode or Wi-Fi on iOS 27: it reads
	/// whatever follows "App-prefs:" as an app's identifier and lands on the Apps list, and it
	/// refuses "prefs:". From the first page, Privacy & Security is one tap away.
	private func _openSettings() {
		guard let settings = URL(string: "App-prefs:") else { return }
		UIApplication.shared.open(settings) { opened in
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
