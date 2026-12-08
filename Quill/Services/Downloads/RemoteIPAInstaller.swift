import Foundation
import UIKit
import AltSourceKit

/// Downloads an IPA from a link, imports it, signs it with the selected certificate
/// and opens the install sheet. Used by the "Install IPA from URL" shortcut,
/// quill:///install/ links and the share extension. A link that turns out to be
/// a source instead of an IPA is added as a source.
@MainActor
enum RemoteIPAInstaller {
	enum Failure: LocalizedError {
		case notALink
		case download(Int)
		case notAnIPA
		case badInstallLink
		case sourceAlreadyAdded(String)

		var errorDescription: String? {
			switch self {
			case .notALink: return .localized("That isn't a web link. Use a link that starts with https://.")
			case .download(404): return .localized("Nothing was found at that link. It may have been moved or deleted.")
			case .download(401), .download(403): return .localized("The website refused the download. The link may need you to sign in, or it may have expired.")
			case .download(let code): return String(format: .localized("Couldn't download the file (error %ld). Check the link and try again."), code)
			case .notAnIPA: return .localized("That link didn't give Quill an app. Make sure it goes straight to an .ipa file, not a web page about it.")
			case .sourceAlreadyAdded(let name): return String(format: .localized("%@ is already in your sources."), name)
			case .badInstallLink: return .localized("Quill couldn't read that install link. Ask for a direct link to the .ipa file instead.")
			}
		}
	}

	/// Accepts http(s) links and itms-services install links.
	static func validated(_ url: URL) -> URL? {
		guard let scheme = url.scheme?.lowercased() else { return nil }
		if scheme == "itms-services" { return url }
		guard scheme == "https" || scheme == "http", url.host != nil else { return nil }
		return url
	}

	/// An itms-services link points at a manifest that names the IPA; anything else is used as is.
	static func resolve(_ url: URL) async throws -> URL {
		guard url.scheme?.lowercased() == "itms-services" else { return url }
		guard
			let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "url" })?.value,
			let manifestURL = URL(string: value), manifestURL.scheme?.lowercased() == "https"
		else { throw Failure.badInstallLink }
		var request = URLRequest(url: manifestURL)
		request.timeoutInterval = 30
		let (data, response) = try await URLSession.shared.data(for: request)
		if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw Failure.download(http.statusCode) }
		guard
			let manifest = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
			let items = manifest["items"] as? [[String: Any]],
			let assets = items.first?["assets"] as? [[String: Any]],
			let link = assets.first(where: { $0["kind"] as? String == "software-package" })?["url"] as? String,
			let ipa = URL(string: link), validated(ipa) != nil, ipa.scheme?.lowercased() != "itms-services"
		else { throw Failure.badInstallLink }
		return ipa
	}

	private static var _lastOffer: (url: URL, date: Date)?

	/// Asks before installing a link that came from outside Quill (the share sheet or a quill:// link).
	static func confirmAndStart(_ url: URL) {
		guard validated(url) != nil else { return }
		if let last = _lastOffer, last.url == url, Date().timeIntervalSince(last.date) < 60 { return }
		_lastOffer = (url, Date())
		UIAlertController.showAlertWithCancel(
			title: .localized("Install This App?"),
			message: .localized("Quill will download this file, sign it with your selected certificate and install it. Only install apps you trust.") + "\n\n\(url.absoluteString)",
			actions: [
				UIAlertAction(title: .localized("Install"), style: .default) { _ in
					Task { @MainActor in start(url) }
				}
			]
		)
	}

	/// Runs the whole flow and reports failures in an alert.
	static func start(_ url: URL) {
		Task {
			do { _ = try await install(from: url) }
			catch is CancellationError {}
			catch {
				UINotificationFeedbackGenerator().notificationOccurred(.error)
				UIAlertController.showAlertWithOk(title: .localized("Couldn't Install"), message: error.localizedDescription)
			}
		}
	}

	/// Returns the imported app's name.
	@discardableResult
	static func install(from url: URL) async throws -> String {
		guard let link = validated(url) else { throw Failure.notALink }
		let url = try await resolve(link)

		let progressID = ImportProgress.shared.begin(url.lastPathComponent)
		var importSucceeded = false
		defer { ImportProgress.shared.finish(progressID, success: importSucceeded) }
		let lease = UpdateBackgroundLease()
		defer { lease.end() }

		var request = URLRequest(url: url)
		request.timeoutInterval = 60
		let (temporary, response) = try await URLSession.shared.download(for: request, delegate: ImportDownloadProgress(id: progressID))
		if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
			throw Failure.download(http.statusCode)
		}
		if let name = try await addSourceIfSource(at: temporary, url: url) {
			importSucceeded = true
			UINotificationFeedbackGenerator().notificationOccurred(.success)
			UIAlertController.showAlertWithOk(title: .localized("Source Added"), message: String(format: .localized("%@ was added to your sources."), name))
			return name
		}
		if let mime = response.mimeType?.lowercased(), mime.hasPrefix("text/html") {
			throw Failure.notAnIPA
		}

		let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
		try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		defer { try? FileManager.default.removeItem(at: folder) }
		let name = response.suggestedFilename.flatMap { $0.lowercased().hasSuffix(".ipa") || $0.lowercased().hasSuffix(".tipa") ? $0 : nil } ?? "download.ipa"
		let ipa = folder.appendingPathComponent(name)
		try FileManager.default.moveItem(at: temporary, to: ipa)

		let imported: Imported = try await withCheckedThrowingContinuation { continuation in
			FR.handlePackageFile(ipa, progressID: progressID, onImported: { continuation.resume(returning: $0) }) { error in
				if let error { continuation.resume(throwing: error) }
			}
		}
		importSucceeded = true
		let appName = imported.name ?? url.lastPathComponent

		// Sign straight away when there's a working certificate; otherwise let the person pick one.
		guard let certificate = UpdateResigner.usable(CertificateExpiry.selected) else {
			NotificationRouter.shared.signApp = AnyApp(base: imported)
			return appName
		}
		var options = OptionsManager.shared.options
		if let identifier = imported.identifier, let replacement = options.identifiers[identifier] { options.appIdentifier = replacement }
		if let original = imported.name, let replacement = options.displayNames[original] { options.appName = replacement }
		if let saved = CustomAppLook.name(for: imported.identifier) { options.appName = saved }
		let icon = CustomAppLook.icon(for: imported.identifier)

		let signed: Signed = try await withCheckedThrowingContinuation { continuation in
			FR.signPackageFile(imported, using: options, icon: icon, certificate: certificate, onSigned: { continuation.resume(returning: $0) }) { error in
				if let error { continuation.resume(throwing: error) }
			}
		}
		if options.post_deleteAppAfterSigned { Storage.shared.deleteApp(for: imported) }
		NotificationRouter.shared.openLibrary = true
		NotificationCenter.default.post(name: .init("Quill.installApp"), object: signed)
		return appName
	}

	/// IPAs are zip files. If the download isn't one, check whether it's a source and add it.
	/// Returns the source's name, or `nil` when the file isn't a source either.
	private static func addSourceIfSource(at file: URL, url: URL) async throws -> String? {
		guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
		let magic = (try? handle.read(upToCount: 2)) ?? Data()
		try? handle.close()
		guard magic != Data([0x50, 0x4B]) else { return nil }
		guard
			let data = try? Data(contentsOf: file, options: .mappedIfSafe),
			let repository = try? JSONDecoder().decode(ASRepository.self, from: data)
		else { return nil }

		let identifier = repository.id ?? url.absoluteString
		let name = repository.name ?? url.host ?? url.absoluteString
		guard !Storage.shared.sourceExists(identifier) else {
			throw Failure.sourceAlreadyAdded(name)
		}
		try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
			Storage.shared.addSource(url, repository: repository, id: identifier) { error in
				if let error { continuation.resume(throwing: error) } else { continuation.resume() }
			}
		}
		return name
	}
}
