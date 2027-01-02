import UIKit
import CoreData
import NimbleExtensions

/// Signs every app selected in the Library with the selected certificate, one at a time,
/// using what each app would get from its own signing screen.
@MainActor
final class BulkSigner: ObservableObject {
	static let shared = BulkSigner()

	@Published private(set) var isRunning = false

	private init() {}

	func confirm(_ apps: [AppInfoPresentable]) {
		guard !isRunning, !apps.isEmpty else { return }
		guard let certificate = CertificateExpiry.selected else {
			UIAlertController.showAlertWithOk(
				title: .localized("No Certificate"),
				message: .localized("Please go to settings and import a valid certificate"),
				isCancel: true
			)
			return
		}
		UIAlertController.showAlertWithCancel(
			title: .localized("Sign Selected Apps?"),
			message: String(format: .localized("Apps: %1$ld\nCertificate: %2$@"), apps.count, certificate.displayName),
			actions: [
				UIAlertAction(title: .localized("Sign"), style: .default) { _ in
					Task { @MainActor in await self._sign(apps, with: certificate) }
				}
			]
		)
	}

	private func _sign(_ apps: [AppInfoPresentable], with certificate: CertificatePair) async {
		guard !isRunning else { return }
		isRunning = true
		defer { isRunning = false }

		var signed: [Signed] = []
		var failures: [String] = []
		for app in apps {
			// Deleted while an earlier one was signing.
			if let object = app as? NSManagedObject, object.managedObjectContext == nil { continue }
			let name = app.name ?? .localized("Unknown")
			do {
				if let existing = app as? Signed {
					signed.append(try await CertificateResigner.shared.resign(existing, with: certificate))
				} else {
					signed.append(try await _signImported(app, with: certificate))
				}
			} catch is CancellationError {
				break
			} catch {
				failures.append("\(name): \(error.localizedDescription)")
			}
		}

		_report(signed: signed, failures: failures)
	}

	private func _signImported(_ app: AppInfoPresentable, with certificate: CertificatePair) async throws -> Signed {
		let global = OptionsManager.shared.options
		var options = SigningPresets.shared.preset(for: app.identifier) ?? global
		var icon: UIImage?

		if let identifier = app.identifier {
			if global.ppqProtection, certificate.ppQCheck {
				options.appIdentifier = "\(identifier).\(global.ppqString)"
			}
			if let replacement = options.identifiers[identifier] {
				options.appIdentifier = replacement
			}
		}
		if let name = app.name, let replacement = options.displayNames[name] {
			options.appName = replacement
		}
		if CustomAppLook.hasSaved(for: app.identifier) {
			icon = CustomAppLook.icon(for: app.identifier)
			options.appName = options.appName ?? CustomAppLook.name(for: app.identifier)
		}
		for file in TweakFiles.remembered(for: app.identifier)?.found ?? [] where !options.injectionFiles.contains(where: { $0.path == file.path }) {
			options.injectionFiles.append(file)
		}

		let blocking = options.signingOption == .default
			? AppCompatibility.issues(
				for: app,
				certificate: certificate,
				identifier: options.appIdentifier ?? app.identifier,
				appMegabytes: nil,
				keptExtensions: Set(options.keptExtensions)
			).first(where: \.isBlocking)
			: nil
		if let blocking { throw _Blocked(errorDescription: blocking.message) }

		let signed: Signed = try await withCheckedThrowingContinuation { continuation in
			FR.signPackageFile(app, using: options, icon: icon, certificate: certificate, onSigned: { continuation.resume(returning: $0) }) { error in
				if let error { continuation.resume(throwing: error) }
			}
		}
		if options.post_deleteAppAfterSigned { Storage.shared.deleteApp(for: app) }
		return signed
	}

	private struct _Blocked: LocalizedError {
		let errorDescription: String?
	}

	private func _report(signed: [Signed], failures: [String]) {
		var message = String(format: .localized("Signed: %ld"), signed.count)
		if !failures.isEmpty {
			message += "\n\n" + failures.joined(separator: "\n\n")
		}
		guard !signed.isEmpty else {
			if !failures.isEmpty {
				UIAlertController.showAlertWithOk(title: .localized("Nothing Was Signed"), message: failures.joined(separator: "\n\n"))
			}
			return
		}
		UIAlertController.showAlertWithCancel(
			title: failures.isEmpty ? .localized("Signing Finished") : .localized("Some Apps Weren't Signed"),
			message: message,
			actions: [
				UIAlertAction(title: .localized("Install"), style: .default) { _ in
					CertificateResigner.shared.queueInstalls(signed)
				}
			]
		)
	}
}
