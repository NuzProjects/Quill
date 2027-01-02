import NimbleExtensions
import UIKit

/// Opens quill:// links, and app files sent to Quill from elsewhere.
@MainActor
enum LinkHandler {
	/// A control can run before Quill is on screen, where pickers don't open and the
	/// clipboard can't be read, so wait until it's active.
	static func openFromControl(_ url: URL) {
		Task {
			for _ in 0..<100 where UIApplication.shared.applicationState != .active {
				try? await Task.sleep(nanoseconds: 50_000_000)
			}
			open(url, fromControl: true)
		}
	}

	/// `fromControl` is true only for Quill's own controls, never for a link from a website or another app.
	static func open(_ url: URL, fromControl: Bool = false) {
		// quill:// is the main link. feather:// keeps working for links made before the rename.
		guard let scheme = url.scheme?.lowercased(), scheme == "quill" || scheme == "feather" else {
			if ["ipa", "tipa"].contains(url.pathExtension.lowercased()) { _importApp(at: url) }
			return
		}

		switch url.host {
		case "import-certificate":
			_importCertificate(from: url)
		// A link sent from the share sheet extension.
		case "share":
			_ = ShareInbox.take()
			if let link = _value("url", in: url).flatMap(URL.init(string:)) {
				RemoteIPAInstaller.confirmAndStart(link)
			}
		// Control Center, Lock Screen and Action button controls
		case "import":
			NotificationRouter.shared.importIPA = true
		case "app-updates":
			NotificationRouter.shared.openLibrary = true
			Task {
				await SourceUpdateChecker.check(force: true)
				await GitHubReleases.shared.check(force: true)
			}
		case "paste":
			// Only for the control, not for links from elsewhere.
			guard fromControl else { return }
			// The person tapped the control on purpose, so reading the clipboard here is expected.
			let strings = [UIPasteboard.general.url?.absoluteString, UIPasteboard.general.string].compactMap { $0 }
			ClipboardImport.shared.paste(strings)
			NotificationRouter.shared.openLibrary = true
		case "sign-latest":
			_signLatest()
		case "certificates":
			if let certificate = Storage.shared.selectedCertificate {
				NotificationRouter.shared.certificate = certificate
			}
		case "udid":
			AppleIDAccount.receiveDetectedUDID(_value("value", in: url) ?? "")
		case "export-certificate":
			let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
			guard let template = items.last(where: { $0.name.lowercased() == "callback_template" })?.value?.removingPercentEncoding else { return }
			FR.exportCertificateAndOpenUrl(using: template)
		default:
			_openAddress(in: url)
		}
	}

	private static func _value(_ name: String, in url: URL) -> String? {
		URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
	}

	/// quill://source/https://… and quill://install/https://…
	private static func _openAddress(in url: URL) {
		if let source = url.validatedScheme(after: "/source/") {
			UIAlertController.showAlertWithCancel(
				title: .localized("Add Source?"),
				message: .localized("A link wants to add this source to Quill. Only add sources you trust.") + "\n\n\(source)",
				actions: [
					UIAlertAction(title: .localized("Add"), style: .default) { _ in
						FR.handleSource(source) { }
					}
				]
			)
		}
		if let address = url.validatedScheme(after: "/install/"), let download = URL(string: address) {
			UIAlertController.showAlertWithCancel(
				title: .localized("Install"),
				message: .localized("Do you want to download and install this file?") + "\n\n\(download)",
				actions: [
					UIAlertAction(title: .localized("Install"), style: .default) { _ in
						// Download, sign and open the install sheet, like the message promises.
						Task { @MainActor in RemoteIPAInstaller.start(download) }
					}
				]
			)
		}
	}

	private static func _signLatest() {
		let request = Imported.fetchRequest()
		request.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false)]
		request.fetchLimit = 1
		if let latest = (try? Storage.shared.context.fetch(request))?.first {
			NotificationRouter.shared.signApp = AnyApp(base: latest)
		} else {
			NotificationRouter.shared.importIPA = true
		}
	}

	private static func _importCertificate(from url: URL) {
		func value(_ name: String) -> String? { _value(name, in: url)?.removingPercentEncoding }
		guard
			let p12Base64 = value("p12"),
			let provisionBase64 = value("mobileprovision"),
			let passwordData = value("password").flatMap({ Data(base64Encoded: $0) }),
			let password = String(data: passwordData, encoding: .utf8)
		else { return }

		let generator = UINotificationFeedbackGenerator()
		generator.prepare()

		guard
			let p12URL = FileManager.default.decodeAndWrite(base64: p12Base64, pathComponent: ".p12"),
			let provisionURL = FileManager.default.decodeAndWrite(base64: provisionBase64, pathComponent: ".mobileprovision"),
			FR.checkPasswordForCertificate(for: p12URL, with: password, using: provisionURL)
		else {
			generator.notificationOccurred(.error)
			return
		}

		let decoded = CertificateReader(provisionURL).decoded
		let name = decoded?.Name ?? decoded?.TeamName ?? .localized("Unknown")
		UIAlertController.showAlertWithCancel(
			title: .localized("Add Certificate?"),
			message: String(format: .localized("A link wants to add the certificate \"%@\" to Quill. Only add certificates you trust."), name),
			actions: [
				UIAlertAction(title: .localized("Add"), style: .default) { _ in
					FR.handleCertificateFiles(p12URL: p12URL, provisionURL: provisionURL, p12Password: password) { error in
						if let error {
							UIAlertController.showAlertWithOk(title: .localized("Error"), message: error.localizedDescription)
						} else {
							generator.notificationOccurred(.success)
						}
					}
				}
			]
		)
	}

	private static func _importApp(at url: URL) {
		// A file opened in place can sit in the other app's folder, and reading it needs this.
		// It isn't only File Provider files (iOS 27 does it for "Open in" too). False just
		// means no access had to be granted.
		let scoped = url.startAccessingSecurityScopedResource()
		// "Sign with Quill": an IPA shared from Safari, Files or another app
		// opens the signing screen as soon as it's imported.
		let signAfter = UserDefaults.standard.object(forKey: "Quill.signAfterOpening") as? Bool ?? true
		FR.handlePackageFile(url) { result in
			if scoped { url.stopAccessingSecurityScopedResource() }
			guard case .success(let imported) = result else { return }
			Task { @MainActor in AutoClean.recordImport(imported.uuid, from: url) }
			// iOS leaves its own copy behind in Documents/Inbox, which would pile up.
			let inbox = URL.documentsDirectory.appendingPathComponent("Inbox").resolvingSymlinksInPath()
			if url.resolvingSymlinksInPath().deletingLastPathComponent().path == inbox.path {
				try? FileManager.default.removeItem(at: url)
			}
			if signAfter { NotificationRouter.shared.signApp = AnyApp(base: imported) }
		}
	}
}
