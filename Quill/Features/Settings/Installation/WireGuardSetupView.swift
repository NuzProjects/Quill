import SwiftUI
import NimbleViews

/// Sets up the free WireGuard app to do LocalDevVPN's job, now that it's off the App Store.
struct WireGuardSetupView: View {
	@AppStorage(LoopbackVPN.enabledKey) private var _isOn = false
	@State private var _portTaken = false

	var body: some View {
		NBList(.localized("WireGuard")) {
			Section {
				Toggle(.localized("Use WireGuard"), systemImage: "network", isOn: $_isOn)
			} footer: {
				if _portTaken {
					Text(.localized("Another app is already answering WireGuard. Close SideStore, SideInstaller or similar apps, then turn this off and on again."))
				} else {
					Text(.localized("Quill answers the WireGuard app on this device, so idevice installs, JIT and My iPhone work without LocalDevVPN."))
				}
			}

			if _isOn {
				Section {
					Button(.localized("Get WireGuard"), systemImage: "arrow.down.app") {
						UIApplication.open("https://apps.apple.com/us/app/wireguard/id1441195209")
					}
					Button(.localized("Add Quill Tunnel to WireGuard"), systemImage: "square.and.arrow.up") {
						_shareTunnel()
					}
				} footer: {
					Text(.localized("Install WireGuard, add the tunnel by choosing WireGuard in the share sheet, then turn it on. To keep it on, edit the tunnel in WireGuard and enable On-Demand for Wi-Fi and cellular. Stay on Wi-Fi when you use it: WireGuard stops in Airplane Mode."))
				}
			}
		}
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
