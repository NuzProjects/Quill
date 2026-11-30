import Foundation
import UIKit

/// One-tap updates for apps that came from a source: downloads the new version,
/// signs it the way the old one was signed (same certificate, options, icon and name),
/// replaces the old copy and opens the install sheet.
@MainActor
final class SourceAppUpdater: ObservableObject {
	static let shared = SourceAppUpdater()
	@Published private(set) var busy: Set<String> = []

	enum Failure: LocalizedError {
		case download(Int)
		var errorDescription: String? {
			switch self {
			case .download(let code):
				return String(format: .localized("Couldn't download the update (error %ld). The source's link may be broken or expired, so try again later."), code)
			}
		}
	}

	private init() {}

	func update(_ update: AppUpdate, replacing app: AppInfoPresentable) {
		Task {
			do { try await run(update, replacing: app) }
			catch is CancellationError {}
			catch {
				UINotificationFeedbackGenerator().notificationOccurred(.error)
				UIAlertController.showAlertWithOk(title: .localized("Update Failed"), message: error.localizedDescription)
			}
		}
	}

	func run(_ update: AppUpdate, replacing app: AppInfoPresentable) async throws {
		let key = update.localUUID
		guard !busy.contains(key) else { return }
		busy.insert(key); defer { busy.remove(key) }

		let plan = UpdateResignPlan(replacing: app)
		// An imported (unsigned) app is replaced in place. A signed one keeps its
		// signed copy until the new version is signed, so nothing is lost if signing fails.
		let replacingImport = app.isSigned ? nil : app.uuid

		let progressID = ImportProgress.shared.begin(update.appName)
		var importSucceeded = false
		defer { ImportProgress.shared.finish(progressID, success: importSucceeded) }
		let lease = UpdateBackgroundLease()
		defer { lease.end() }

		let delegate = ImportDownloadProgress(id: progressID)
		var request = URLRequest(url: update.downloadURL)
		request.timeoutInterval = 60
		let (temporary, response) = try await URLSession.shared.download(for: request, delegate: delegate)
		if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
			throw Failure.download(http.statusCode)
		}

		let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
		try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		defer { try? FileManager.default.removeItem(at: folder) }
		let ipa = folder.appendingPathComponent("update.ipa")
		try FileManager.default.moveItem(at: temporary, to: ipa)

		let imported: Imported = try await withCheckedThrowingContinuation { continuation in
			FR.handlePackageFile(
				ipa,
				sourceProvenance: update.sourceProvenance,
				replacingImport: replacingImport,
				progressID: progressID,
				onImported: { continuation.resume(returning: $0) }
			) { error in
				if let error { continuation.resume(throwing: error) }
			}
		}
		importSucceeded = true
		UpdateManager.shared.markHandled(update.localUUID)
		// An unsigned app only goes to the signing screen if the person asked for that in Settings.
		if !plan.oldWasSigned, UserDefaults.standard.object(forKey: "Quill.signAfterOpening") as? Bool == false { return }
		try await UpdateResigner.finish(imported, plan: plan)
	}
}
