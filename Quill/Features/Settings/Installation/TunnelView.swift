import SwiftUI
import NimbleViews
import IDeviceSwift

struct TunnelView: View {
	@State private var _isImportingPairingPresenting = false
	@State private var _isPairing = false

	@State var doesHavePairingFile = false
	@State private var isLocalDevVpnAvailable = false
	@AppStorage(VPNConnector.enabledKey) private var _autoConnectVPN = false

	var body: some View {
		Group {
			Section {
				if #available(iOS 17.4, *) {
				} else {
					_tunnelInfo()
					TunnelHeaderView()
				}
			} footer: {
				if doesHavePairingFile, PairingHealth.isRefused {
					Text(JITError.pairingRefused.localizedDescription)
				} else if doesHavePairingFile {
					Text(.localized("Seems like you've gotten your hands on your pairing file!"))
				} else {
					Text(OnDevicePairing.isSupported
						? .localized("No pairing file yet. Quill can make one here, no computer needed.")
						: .localized("No pairing file yet. Before iOS 27, making one takes a computer once. To install without a computer, choose Server above."))
				}
			}

			Section {
				if OnDevicePairing.isSupported {
					Button(.localized("Pair Without a Computer"), systemImage: "iphone") {
						_isPairing = true
					}
				}
				Button(.localized("Import Pairing File"), systemImage: "square.and.arrow.down") {
					_isImportingPairingPresenting = true
				}
				if #available(iOS 17.4, *) {
				} else {
					Button(.localized("Restart Heartbeat"), systemImage: "arrow.counterclockwise") {
						HeartbeatManager.shared.start(true)

						DispatchQueue.global(qos: .userInitiated).async {
							if !HeartbeatManager.shared.checkSocketConnection().isConnected {
								DispatchQueue.main.async {
									UIAlertController.showAlertWithOk(
										title: "Socket",
										message: "Unable to connect to TCP. Make sure you have loopback VPN enabled and you are on WiFi or Airplane mode."
									)
								}
							}
						}
					}
				}
			}

			Section {
				NavigationLink {
					WireGuardSetupView()
				} label: {
					Label(.localized("WireGuard"), systemImage: "network")
				}
			} footer: {
				Text(.localized("idevice installs need a VPN that loops back to this device. LocalDevVPN was removed from the App Store, so use the free WireGuard app unless you already have LocalDevVPN.") + "\n\n" + .localized("To keep WireGuard on, enable On-Demand for Wi-Fi and cellular in the tunnel's settings, inside the WireGuard app."))
			}

			if isLocalDevVpnAvailable {
				Section {
					Toggle(.localized("Auto-VPN Connection"), systemImage: "bolt.horizontal", isOn: $_autoConnectVPN)
					Button(.localized("Connect to LocalDevVPN"), systemImage: "link") {
						UIApplication.open("localdevvpn://enable?scheme=feather")
					}
				} footer: {
					Text(.localized("Before an idevice install, Quill checks that LocalDevVPN is connected. If it isn't, Quill opens LocalDevVPN to connect and brings you back to finish the install. iOS doesn't let an app turn on another app's VPN silently, so you'll see LocalDevVPN for a moment."))
				}
			}

			// The guide is for making the file on a computer.
			if !OnDevicePairing.isSupported {
				NBSection(.localized("Help")) {
					Button(.localized("Pairing File Guide"), systemImage: "questionmark.circle") {
						UIApplication.open("https://github.com/claration/Impactor#pairing-file")
					}
				}
			}
		}
		.onDevicePairing(isPresented: $_isPairing) {
			doesHavePairingFile = FileManager.default.fileExists(atPath: HeartbeatManager.pairingFile())
		}
		.sheet(isPresented: $_isImportingPairingPresenting) {
			FileImporterRepresentableView(
				allowedContentTypes:  [.xmlPropertyList, .plist, .mobiledevicepairing],
				onDocumentsPicked: { urls in
					guard let selectedFileURL = urls.first else { return }
					FR.movePairing(selectedFileURL)
					doesHavePairingFile = true
				}
			)
			.ignoresSafeArea()
		}
		.onAppear {
			doesHavePairingFile = FileManager.default.fileExists(atPath: HeartbeatManager.pairingFile())
				? true
				: false
			if let url = URL(string: "localdevvpn://") {
				isLocalDevVpnAvailable = UIApplication.shared.canOpenURL(url)
			} else {
				isLocalDevVpnAvailable = false
			}
		}
	}

	@ViewBuilder
	private func _tunnelInfo() -> some View {
		HStack {
			VStack(alignment: .leading, spacing: 6) {
				Text(.localized("Heartbeat"))
					.font(.headline)
				Text(.localized("The heartbeat is activated in the background, it will restart when the app is re-opened or prompted. If the status below is pulsing, that means its healthy."))
					.font(.subheadline)
					.foregroundStyle(Color(uiColor: .secondaryLabel))
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
		}
	}
}
