import Foundation
import UIKit

/// Downloads an IPA from a link, imports it, signs it with the selected certificate
/// and opens the install sheet. Used by the "Install IPA from URL" shortcut,
/// quill:///install/ links and the share extension.
@MainActor
enum RemoteIPAInstaller {
	enum Failure: LocalizedError {
		case notALink
		case download(Int)
		case notAnIPA

		var errorDescription: String? {
			switch self {
			case .notALink: return .localized("That isn't a web link. Use a link that starts with https://.")
			case .download(404): return .localized("Nothing was found at that link. It may have been moved or deleted.")
			case .download(401), .download(403): return .localized("The website refused the download. The link may need you to sign in, or it may have expired.")
			case .download(let code): return String(format: .localized("Couldn't download the file (error %ld). Check the link and try again."), code)
			case .notAnIPA: return .localized("That link didn't give Quill an app. Make sure it goes straight to an .ipa file, not a web page about it.")
			}
		}
	}

	/// Accepts http(s) links only.
	static func validated(_ url: URL) -> URL? {
		guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", url.host != nil else { return nil }
		return url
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
		guard let url = validated(url) else { throw Failure.notALink }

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
}
