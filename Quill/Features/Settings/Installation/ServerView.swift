import SwiftUI
import NimbleJSON
import NimbleViews

extension ServerView {
	struct ServerPackModel: Decodable {
		static let url = "https://quill.madebynuz.dev/pack.json"

		func save() throws {
			try FileManager.forceWrite(content: key, to: "server.pem")
			try FileManager.forceWrite(content: cert, to: "server.crt")
			try FileManager.forceWrite(content: info.domains.commonName, to: "commonName.txt")
		}

		var cert: String
		var ca: String
		var key: String
		var info: ServerPackInfo

		private enum CodingKeys: String, CodingKey {
			case cert, ca, key1, key2, info
		}

		init(from decoder: Decoder) throws {
			let container = try decoder.container(keyedBy: CodingKeys.self)
			cert = try container.decode(String.self, forKey: .cert)
			ca = try container.decode(String.self, forKey: .ca)
			let key1 = try container.decode(String.self, forKey: .key1)
			let key2 = try container.decode(String.self, forKey: .key2)
			key = key1 + key2
			info = try container.decode(ServerPackInfo.self, forKey: .info)
		}

		struct ServerPackInfo: Decodable {
			var issuer: Domains
			var domains: Domains
		}

		struct Domains: Decodable {
			var commonName: String

			private enum CodingKeys: String, CodingKey {
				case commonName = "commonName"
			}
		}
	}
}

struct ServerView: View {
	@AppStorage("Feather.ipFix") private var _ipFix: Bool = false
	@AppStorage("Feather.serverMethod") private var _serverMethod: Int = 1
	private let _serverMethods: [String] = [.localized("Fully Local"), .localized("Semi Local"), .localized("Own Certificate")]

	private let _dataService = NBFetchService()
	private let _serverPackUrl = ServerPackModel.url

	@Environment(\.scenePhase) private var _scenePhase
	@State private var _isTrusted = false
	@State private var _isMade = false

	private var _ownCertificate: some View {
		Section {
			LabeledContent(.localized("Certificate")) {
				Text(_isTrusted ? String.localized("Trusted") : _isMade ? String.localized("Not trusted yet") : String.localized("Not made"))
			}
			Button(_isMade ? String.localized("Download Again") : String.localized("Make and Download"), systemImage: "lock.shield") {
				_run(replacing: false)
			}
			if _isMade {
				Button(.localized("Make a New One"), systemImage: "arrow.clockwise") {
					_run(replacing: true)
				}
			}
		} footer: {
			Text(.localized("Experimental. Quill makes the certificate on this device, for this device only.\n\n1. Tap Make and Download, then Allow in Safari.\n2. In Settings, tap Profile Downloaded and install it.\n3. In Settings → General → About → Certificate Trust Settings, turn it on.\n\nTo remove it later, delete the profile in Settings → General → VPN & Device Management."))
		}
		.onAppear(perform: _check)
		.onChange(of: _scenePhase) { phase in
			if phase == .active { _check() }
		}
	}

	private func _check() {
		_isMade = LocalCertificate.exists
		_isTrusted = LocalCertificate.isTrusted
	}

	private func _run(replacing: Bool) {
		do {
			if replacing || !LocalCertificate.exists { try LocalCertificate.make() }
			_check()
			try LocalCertificate.offerToInstall()
		} catch {
			UIAlertController.showAlertWithOk(title: .localized("Error"), message: error.localizedDescription)
		}
	}

	var body: some View {
		Group {
			Section {
				Picker(.localized("Server Type"), systemImage: "server.rack", selection: $_serverMethod) {
					ForEach(_serverMethods.indices, id: \.description) { index in
						Text(_serverMethods[index]).tag(index)
					}
				}
				Toggle(.localized("Only use localhost address"), systemImage: "lifepreserver", isOn: $_ipFix)
					.disabled(_serverMethod != 1)
			}

			if _serverMethod == 2 {
				_ownCertificate
			}

			Section {
				Button(.localized("Update SSL Certificates"), systemImage: "arrow.down.doc") {
					FR.downloadSSLCertificates(from: _serverPackUrl) { success in
						if success {
							DispatchQueue.main.async {
								UIAlertController.showAlertWithOk(
									title: .localized("SSL Certificates"),
									message: .localized("Certificates updated successfully.")
								)
							}
						} else {
							DispatchQueue.main.async {
								UIAlertController.showAlertWithOk(
									title: .localized("SSL Certificates"),
									message: .localized("Failed to download, check your internet connection and try again.")
								)
							}
						}
					}
				}
			}
		}
	}
}
