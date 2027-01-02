import CoreData

extension Storage {
	func importedApp(withUUID uuid: String) -> Imported? {
		_first(Imported.fetchRequest(), uuid: uuid)
	}

	func signedApp(withUUID uuid: String) -> Signed? {
		_first(Signed.fetchRequest(), uuid: uuid)
	}

	/// The Library app with this uuid, signed or not.
	func app(withUUID uuid: String) -> AppInfoPresentable? {
		if let signed = signedApp(withUUID: uuid) { return signed }
		return importedApp(withUUID: uuid)
	}

	private func _first<T: NSManagedObject>(_ request: NSFetchRequest<T>, uuid: String) -> T? {
		request.predicate = NSPredicate(format: "uuid == %@", uuid)
		request.fetchLimit = 1
		return try? context.fetch(request).first
	}

	func getUuidDirectory(for app: AppInfoPresentable) -> URL? {
		guard let uuid = app.uuid else { return nil }
		return app.isSigned
			? FileManager.default.signed(uuid)
			: FileManager.default.unsigned(uuid)
	}

	func getAppDirectory(for app: AppInfoPresentable) -> URL? {
		guard let url = getUuidDirectory(for: app) else { return nil }
		return FileManager.default.getPath(in: url, for: "app")
	}

	@MainActor
	func deleteApp(for app: AppInfoPresentable) {
		do {
			if let url = getUuidDirectory(for: app) {
				try? FileManager.default.removeItem(at: url)
			}
			deleteSourceMetadata(for: app.uuid)
			GitHubReleases.shared.remove(app.uuid)
			SigningHistory.shared.remove(app.uuid)
			if let object = app as? NSManagedObject {
				context.delete(object)
			}
			saveContext()
		}
	}

	func getCertificate(from app: AppInfoPresentable) -> CertificatePair? {
		if let signed = app as? Signed {
			return signed.certificate
		}
		return nil
	}
}

struct AnyApp: Identifiable {
	let base: AppInfoPresentable
	var archive: Bool = false
	/// With `archive`, always show the share sheet (AirDrop, Messages, Save to Files)
	/// instead of following the "Show Sheet when Exporting" setting.
	var share: Bool = false
	/// Show a QR code that installs the app on a second device.
	var otherDevice: Bool = false
	var replacementUUID: String? = nil
	var preferredIdentifier: String? = nil

	var id: String {
		base.uuid ?? UUID().uuidString
	}
}

protocol AppInfoPresentable {
	var name: String? { get }
	var version: String? { get }
	var identifier: String? { get }
	var date: Date? { get }
	var icon: String? { get }
	var uuid: String? { get }
	var source: URL? { get }
	var isSigned: Bool { get }
}

extension Signed: AppInfoPresentable {
	var isSigned: Bool { true }
}

extension Imported: AppInfoPresentable {
	var isSigned: Bool { false }
}
