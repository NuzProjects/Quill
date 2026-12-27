import SwiftUI
import NimbleViews

/// Sets up the free WireGuard app to do LocalDevVPN's job, now that it's off the App Store.
struct WireGuardSetupView: View {
	@AppStorage(LoopbackVPN.enabledKey) private var _isOn = false
	@State private var _portTaken = false

	var body: some View {
		ScrollView {
			_content
				.controlSize(.large)
				.padding(.top, 24)
		}
		.navigationTitle(.localized("WireGuard"))
		.navigationBarTitleDisplayMode(.inline)
		.onAppear { _portTaken = !LoopbackVPN.shared.startIfEnabled() }
		.onChange(of: _isOn) { isOn in
			if isOn {
				_portTaken = !LoopbackVPN.shared.startIfEnabled()
			} else {
				LoopbackVPN.shared.stop()
				_portTaken = false
			}
		}
	}

	/// Laid out like the pairing sheet: what it is, then the steps and their buttons.
	@ViewBuilder
	private var _content: some View {
		if _isOn {
			QuillEmptyState(
				title: .localized("Set Up WireGuard"),
				systemImage: _portTaken ? "exclamationmark.triangle" : "network",
				message: _portTaken
					? .localized("Another app is already answering WireGuard. Close SideStore, SideInstaller or similar apps, then turn this off and on again.")
					: .localized("Three quick steps. Stay on Wi-Fi: WireGuard stops in Airplane Mode.")
			) {
				VStack(alignment: .leading, spacing: 14) {
					_step(1, .localized("Get the free WireGuard app"))
					_step(2, .localized("Add Quill Tunnel, choosing WireGuard in the share sheet"))
					_step(3, .localized("Turn the tunnel on in WireGuard"))
				}
				.padding(.bottom, 16)

				VStack(spacing: 10) {
					Button {
						UIApplication.open("https://apps.apple.com/us/app/wireguard/id1441195209")
					} label: {
						_label(.localized("Get WireGuard"))
					}
					.buttonStyle(.bordered)

					Button(action: _shareTunnel) {
						_label(.localized("Add Quill Tunnel"))
					}
					.buttonStyle(.borderedProminent)

					Button(.localized("Turn Off")) { _isOn = false }
						.buttonStyle(.borderless)
						.font(.callout)
						.padding(.top, 4)
				}
				.frame(maxWidth: 320)

				Text(.localized("To keep it on, enable On-Demand for Wi-Fi and cellular in the tunnel's settings."))
					.font(.caption)
					.foregroundStyle(.secondary)
					.multilineTextAlignment(.center)
					.padding(.top, 12)
			}
		} else {
			QuillEmptyState(
				title: .localized("Use WireGuard"),
				systemImage: "network",
				message: .localized("The free WireGuard app lets idevice installs, JIT and My iPhone work without LocalDevVPN.")
			) {
				Button {
					_isOn = true
				} label: {
					_label(.localized("Turn On"))
				}
				.buttonStyle(.borderedProminent)
				.frame(maxWidth: 320)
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

	private func _label(_ title: String) -> some View {
		Text(title)
			.fontWeight(.semibold)
			.frame(maxWidth: .infinity)
	}

	private func _shareTunnel() {
		// WireGuard names the tunnel after the file.
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("Quill.conf")
		do {
			try WireGuardLoopback.configuration.write(to: url, atomically: true, encoding: .utf8)
			UIActivityViewController.show(activityItems: [url])
		} catch {
			UIAlertController.showAlertWithOk(title: .localized("Error"), message: error.localizedDescription)
		}
	}
}

/// The VPN button for screens that need the device connection.
struct DeviceVPNButton: View {
	var body: some View {
		if VPNConnector.isLocalDevVPNInstalled {
			Button(.localized("Connect to LocalDevVPN"), systemImage: "link") {
				UIApplication.open("localdevvpn://enable?scheme=feather")
			}
		}
		if !VPNConnector.isLocalDevVPNInstalled || LoopbackVPN.isEnabled {
			NavigationLink {
				WireGuardSetupView()
			} label: {
				Label(.localized("Set Up WireGuard"), systemImage: "network")
			}
		}
	}
}
