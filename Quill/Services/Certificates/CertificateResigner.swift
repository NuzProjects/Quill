import UIKit
import NimbleExtensions

extension CertificatePair {
	var snapshot: CertificateSnapshot {
		CertificateSnapshot(id: uuid ?? "", expiration: expiration, revoked: revoked, isAppleID: AppleIDAccount.isAppleID(self))
	}

	var displayName: String {
		nickname
			?? Storage.shared.getProvisionFileDecoded(for: self)?.Name
			?? AppleIDAccount.marker(for: self)?.displayName
			?? .localized("Certificate")
	}
}

/// A certificate that needs attention, the apps it affects and what they can be re-signed with.
struct CertificateProblem: Identifiable {
	let certificate: CertificatePair
	let health: CertificateHealth
	let apps: [Signed]
	/// Nil when there's no certificate that would help.
	let replacement: CertificatePair?

	var id: String { certificate.uuid ?? "" }
}

/// Re-signs every app affected by a revoked, expired or expiring certificate, then installs them one by one.
@MainActor
final class CertificateResigner: ObservableObject {
	static let shared = CertificateResigner()

	@Published private(set) var isRunning = false
	/// Re-signed apps still waiting for their install sheet.
	@Published private(set) var installQueue: [Signed] = []

	private init() {}

	// MARK: Finding problems

	/// Revoked and expired first. `apps` must be newest first.
	static func problems(certificates: [CertificatePair], apps: [Signed]) -> [CertificateProblem] {
		// Only the newest copy of each app counts, so an old copy left behind doesn't keep warning.
		var seen = Set<String>()
		let newest = apps.filter { seen.insert($0.identifier ?? $0.uuid ?? "").inserted }
		let selectedID = CertificateExpiry.selected?.uuid

		return certificates.compactMap { certificate -> CertificateProblem? in
			let health = CertificateRules.health(of: certificate.snapshot)
			guard health != .good else { return nil }
			let affected = newest.filter { $0.certificate?.objectID == certificate.objectID }
			guard !affected.isEmpty || certificate.uuid == selectedID else { return nil }
			return CertificateProblem(
				certificate: certificate,
				health: health,
				apps: affected,
				replacement: replacement(for: certificate, in: certificates)
			)
		}
		.sorted { Self._urgency($0.health) < Self._urgency($1.health) }
	}

	static func replacement(for old: CertificatePair, in certificates: [CertificatePair]) -> CertificatePair? {
		let candidates = certificates.filter {
			$0.objectID == old.objectID || AppCompatibility.deviceIsListed(in: $0) != false
		}
		let choice = CertificateRules.replacement(
			for: old.snapshot,
			candidates: candidates.map(\.snapshot),
			selectedID: CertificateExpiry.selected?.uuid
		)
		return certificates.first { $0.uuid == choice?.id }
	}

	private static func _urgency(_ health: CertificateHealth) -> Int {
		switch health {
		case .revoked: return 0
		case .expired: return 1
		case .expiringSoon: return 2
		case .good: return 3
		}
	}

	// MARK: Re-signing

	func resign(_ problem: CertificateProblem) {
		guard !isRunning, let certificate = problem.replacement, !problem.apps.isEmpty else { return }
		isRunning = true
		installQueue = []
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
		// Quill itself goes last, because installing it closes the app.
		let isQuill: (Signed) -> Bool = { $0.identifier == Bundle.main.bundleIdentifier }
		let apps = problem.apps.filter { !isQuill($0) } + problem.apps.filter(isQuill)

		Task {
			var signed: [Signed] = []
			var failures: [String] = []
			for app in apps where app.managedObjectContext != nil {
				let name = app.name ?? .localized("Unknown")
				do {
					signed.append(try await resign(app, with: certificate))
				} catch is CancellationError {
					break
				} catch {
					failures.append("\(name): \(error.localizedDescription)")
				}
			}

			_switchSelection(from: problem.certificate, to: certificate)
			isRunning = false
			if !signed.isEmpty {
				NotificationRouter.shared.openLibrary = true
				installQueue = signed
			}
			if !failures.isEmpty {
				UIAlertController.showAlertWithOk(
					title: .localized("Some Apps Weren't Re-signed"),
					message: failures.joined(separator: "\n\n")
				)
			}
		}
	}

	/// Opens the install sheet for each of these, one at a time.
	func queueInstalls(_ apps: [Signed]) {
		installQueue = apps
	}

	/// The next re-signed app to install, removed from the queue.
	func nextInstall() -> Signed? {
		installQueue.removeAll { $0.managedObjectContext == nil }
		return installQueue.isEmpty ? nil : installQueue.removeFirst()
	}

	/// A new signature for an installed app, replacing the old copy in the Library.
	func resign(_ app: Signed, with certificate: CertificatePair) async throws -> Signed {
		let options = Self.options(resigning: app)
		let signed: Signed = try await withCheckedThrowingContinuation { continuation in
			FR.signPackageFile(app, using: options, icon: nil, certificate: certificate, onSigned: { continuation.resume(returning: $0) }) { error in
				if let error { continuation.resume(throwing: error) }
			}
		}
		if app.uuid != signed.uuid { Storage.shared.deleteApp(for: app) }
		return signed
	}

	/// What to sign an already signed copy with again.
	static func options(resigning app: Signed) -> Options {
		var options = SigningHistory.shared.options(for: app.uuid) ?? OptionsManager.shared.options
		options.appIdentifier = app.identifier
		options.signingOption = .default
		// The signed copy already has these changes, and applying some of them twice breaks the app.
		options.appName = nil
		options.appVersion = nil
		options.injectionFiles = []
		options.disInjectionFiles = []
		options.removeFiles = []
		options.experiment_replaceSubstrateWithEllekit = false
		options.post_installAppAfterSigned = false
		options.post_deleteAppAfterSigned = false
		if let file = options.appEntitlementsFile, !FileManager.default.fileExists(atPath: file.path) {
			options.appEntitlementsFile = nil
		}
		return options
	}

	/// Moves the selected certificate off one that no longer works well.
	private func _switchSelection(from old: CertificatePair, to new: CertificatePair) {
		guard old.objectID != new.objectID, CertificateExpiry.selected?.objectID == old.objectID,
			  let index = Storage.shared.getAllCertificates().firstIndex(where: { $0.objectID == new.objectID })
		else { return }
		UserDefaults.standard.set(index, forKey: "feather.selectedCert")
		CertificateExpiry.refresh()
		WidgetDataWriter.shared.refresh()
	}
}
