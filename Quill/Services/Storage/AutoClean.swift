import CoreData
import Foundation

/// With "Delete Original After Installing" on, removes what an installed app was signed from:
/// the imported copy in the Library, and the IPA iOS left in Documents/Inbox if it was shared to Quill.
/// The signed copy stays, because reinstalling and re-signing only need that.
@MainActor
enum AutoClean {
	static let enabledKey = "Quill.deleteOriginalAfterInstall"
	/// Signed app UUID to the imported app it came from.
	private static let originalsKey = "Quill.autoClean.originals"
	/// Imported app UUID to the name of its IPA in Documents/Inbox.
	private static let inboxKey = "Quill.autoClean.inbox"

	/// Remembered even while the setting is off, so turning it on also covers apps signed earlier.
	static func recordSigned(_ uuid: String?, from app: AppInfoPresentable) {
		guard let uuid, let source = app.uuid else { return }
		var originals = _read(originalsKey)
		// Re-signing a signed copy keeps pointing at the first import.
		guard let original = app.isSigned ? originals[source] : source else { return }
		originals[uuid] = original
		UserDefaults.standard.set(originals, forKey: originalsKey)
	}

	static func recordImport(_ uuid: String?, from url: URL) {
		guard let uuid, url.deletingLastPathComponent().resolvingSymlinksInPath().path == _inbox.resolvingSymlinksInPath().path else { return }
		var files = _read(inboxKey)
		files[uuid] = url.lastPathComponent
		UserDefaults.standard.set(files, forKey: inboxKey)
	}

	static func installed(_ app: AppInfoPresentable) {
		guard
			UserDefaults.standard.bool(forKey: enabledKey),
			app.isSigned,
			let uuid = app.uuid,
			let original = _read(originalsKey)[uuid]
		else { return }

		let request = Imported.fetchRequest()
		request.predicate = NSPredicate(format: "uuid == %@", original)
		if let imported = try? Storage.shared.context.fetch(request).first {
			Storage.shared.deleteApp(for: imported)
			DevLog.shared.log(.info, "Deleted the original of \(app.name ?? "app") after installing", category: "Install")
		}

		var files = _read(inboxKey)
		if let name = files.removeValue(forKey: original) {
			// A later import can reuse the name, so leave a file another original still points to.
			if !files.values.contains(name) { try? FileManager.default.removeItem(at: _inbox.appendingPathComponent(name)) }
			UserDefaults.standard.set(files, forKey: inboxKey)
		}
	}

	private static var _inbox: URL {
		URL.documentsDirectory.appendingPathComponent("Inbox", isDirectory: true)
	}

	private static func _read(_ key: String) -> [String: String] {
		UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
	}
}
