import Foundation
import UIKit

/// What Quill needs to know about an app before its update replaces it.
/// Taken before the update is imported, because importing can delete the old copy.
@MainActor
struct UpdateResignPlan {
	let oldUUID: String?
	let oldIdentifier: String?
	let oldWasSigned: Bool
	let oldOptions: Options?
	let oldCertificate: CertificatePair?

	init(replacing old: AppInfoPresentable) {
		oldUUID = old.uuid
		oldIdentifier = old.identifier
		oldWasSigned = old.isSigned
		oldOptions = SigningHistory.shared.options(for: old.uuid)
		oldCertificate = Storage.shared.getCertificate(from: old)
	}
}

/// Signs a freshly imported update the same way the app it replaces was signed,
/// then removes the old copy and opens the install sheet.
@MainActor
enum UpdateResigner {
	/// A certificate that can still sign: not revoked, and not expired unless an Apple ID can renew it.
	static func usable(_ certificate: CertificatePair?) -> CertificatePair? {
		guard let certificate, !certificate.revoked else { return nil }
		if let expiration = certificate.expiration, expiration <= Date(), !AppleIDAccount.isAppleID(certificate) { return nil }
		return certificate
	}

	/// The old app's certificate if it still works, otherwise the selected one.
	/// Nil means the person has to pick one on the signing screen.
	static func certificate(for plan: UpdateResignPlan) -> CertificatePair? {
		usable(plan.oldCertificate) ?? usable(CertificateExpiry.selected)
	}

	/// Returns the signed app, or nil when the signing screen was opened instead.
	@discardableResult
	static func finish(_ imported: Imported, plan: UpdateResignPlan) async throws -> Signed? {
		guard plan.oldWasSigned, let certificate = certificate(for: plan) else {
			NotificationCenter.default.post(
				name: .init("Quill.signApp"),
				object: AnyApp(base: imported, replacementUUID: plan.oldWasSigned ? plan.oldUUID : nil, preferredIdentifier: plan.oldIdentifier)
			)
			return nil
		}

		var options = plan.oldOptions ?? OptionsManager.shared.options
		options.appIdentifier = plan.oldIdentifier
		options.appVersion = nil
		options.signingOption = .default
		// The tweaks this app had, in their newest saved versions.
		let remembered = TweakFiles.remembered(for: plan.oldIdentifier)
		let tweaks = TweakFiles.resolve(remembered?.found ?? options.injectionFiles)
		options.injectionFiles = tweaks.found
		let lost = (remembered?.deleted ?? 0) + tweaks.missing.count
		// Keep the icon and name the person picked for this app.
		if let name = CustomAppLook.name(for: imported.identifier) { options.appName = name }
		let icon = CustomAppLook.icon(for: imported.identifier)

		let signed: Signed = try await withCheckedThrowingContinuation { continuation in
			FR.signPackageFile(imported, using: options, icon: icon, certificate: certificate, onSigned: { app in
				continuation.resume(returning: app)
			}) { error in
				if let error { continuation.resume(throwing: error) }
			}
		}

		if let oldUUID = plan.oldUUID, oldUUID != signed.uuid,
		   let old = GitHubReleases.shared.allApps().first(where: { $0.uuid == oldUUID }) {
			Storage.shared.deleteApp(for: old)
		}
		if lost > 0 {
			UIAlertController.showAlertWithOk(
				title: .localized("Updated Without Some Tweaks"),
				message: String(format: .localized("%ld of this app's tweaks are no longer saved, so the update doesn't have them."), lost)
			)
		}
		NotificationCenter.default.post(name: .init("Quill.installApp"), object: signed)
		return signed
	}
}
