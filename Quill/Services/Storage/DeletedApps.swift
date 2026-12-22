import CoreData
import NimbleExtensions
import UIKit

/// Keeps what was last deleted from the Library so shaking the phone can bring it back.
/// Nothing shows until you shake. The files are held until the next delete or the next launch.
@MainActor
final class DeletedApps {
	static let shared = DeletedApps()

	private struct Record {
		let uuid: String
		let isSigned: Bool
		let name: String?
		let attributes: [String: Any]
		let certificate: NSManagedObjectID?
		let sourceMetadata: [String: Any]?
		let tracking: GitHubTracking?
		let update: GitHubTracking?
		let signingOptions: Options?
	}

	private var records: [Record] = []

	private var holdingDirectory: URL {
		URL.applicationSupportDirectory.appendingPathComponent("DeletedApps", isDirectory: true)
	}

	private init() {}

	/// Deletes apps the user picked in the Library, replacing whatever could be undone before.
	func delete(_ apps: [AppInfoPresentable]) {
		discard()
		for app in apps {
			if let record = _hold(app) { records.append(record) }
			Storage.shared.deleteApp(for: app)
		}
	}

	/// Forgets the last delete and removes its files for good.
	func discard() {
		records.removeAll()
		try? FileManager.default.removeItem(at: holdingDirectory)
	}

	/// Clears files left behind by an earlier run, which can no longer be undone.
	func removeLeftovers() {
		if records.isEmpty { discard() }
	}

	/// Moves the app's files aside and remembers its details. Returns nil if it can't be restored later.
	private func _hold(_ app: AppInfoPresentable) -> Record? {
		guard
			let uuid = app.uuid,
			let object = app as? NSManagedObject,
			let folder = Storage.shared.getUuidDirectory(for: app)
		else { return nil }

		do {
			try FileManager.default.createDirectory(at: holdingDirectory, withIntermediateDirectories: true)
			try FileManager.default.moveItem(at: folder, to: holdingDirectory.appendingPathComponent(uuid))
		} catch {
			return nil
		}

		return Record(
			uuid: uuid,
			isSigned: app.isSigned,
			name: app.name,
			attributes: Self._attributes(of: object),
			certificate: (app as? Signed)?.certificate?.objectID,
			sourceMetadata: Storage.shared.sourceMetadata(for: uuid).map { Self._attributes(of: $0) },
			tracking: GitHubReleases.shared.tracking[uuid],
			update: GitHubReleases.shared.updates[uuid],
			signingOptions: SigningHistory.shared.options(for: uuid)
		)
	}

	private static func _attributes(of object: NSManagedObject) -> [String: Any] {
		object.dictionaryWithValues(forKeys: Array(object.entity.attributesByName.keys))
	}

	func offerUndo() {
		guard
			!records.isEmpty,
			UIAccessibility.isShakeToUndoEnabled,
			let top = UIApplication.topViewController(),
			!top.isBeingPresented, !top.isBeingDismissed,
			!(top is UIAlertController)
		else { return }

		let message = records.count == 1
			? String(format: .localized("Restore %@?"), records[0].name ?? .localized("Unknown"))
			: String(format: .localized("Restore %lld apps?"), records.count)

		let alert = UIAlertController(title: .localized("Undo Delete"), message: message, preferredStyle: .alert)
		alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel))
		let undo = UIAlertAction(title: .localized("Undo"), style: .default) { _ in
			DeletedApps.shared._restore()
		}
		alert.addAction(undo)
		alert.preferredAction = undo
		top.present(alert, animated: true)
	}

	private func _restore() {
		let context = Storage.shared.context
		var remaining: [Record] = []

		for record in records {
			let folder = record.isSigned
				? FileManager.default.signed(record.uuid)
				: FileManager.default.unsigned(record.uuid)
			do {
				try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
				try FileManager.default.moveItem(at: holdingDirectory.appendingPathComponent(record.uuid), to: folder)
			} catch {
				remaining.append(record)
				continue
			}

			let app = NSEntityDescription.insertNewObject(forEntityName: record.isSigned ? "Signed" : "Imported", into: context)
			app.setValuesForKeys(record.attributes)
			// The certificate may have been deleted since.
			if let id = record.certificate, let certificate = try? context.existingObject(with: id), !certificate.isDeleted {
				app.setValue(certificate, forKey: "certificate")
			}
			if let values = record.sourceMetadata {
				NSEntityDescription.insertNewObject(forEntityName: "AppSourceMetadata", into: context)
					.setValuesForKeys(values)
			}
			if let tracking = record.tracking {
				GitHubReleases.shared.restore(tracking, update: record.update, for: record.uuid)
			}
			if let options = record.signingOptions {
				SigningHistory.shared.record(options, for: record.uuid)
			}
		}

		records = remaining
		Storage.shared.saveContext()

		if !remaining.isEmpty {
			UIAlertController.showAlertWithOk(
				title: .localized("Couldn't Undo"),
				message: .localized("Some apps couldn't be restored. Shake to try again.")
			)
		}
	}
}

extension UIWindow {
	open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
		super.motionEnded(motion, with: event)
		if motion == .motionShake { DeletedApps.shared.offerUndo() }
	}
}
