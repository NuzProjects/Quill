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

	/// Signs a second copy under its own identifier, leaving the original as it is.
	func duplicate(_ app: AppInfoPresentable) {
		guard !isRunning, let identifier = app.identifier else { return }
		guard let certificate = CertificateExpiry.selected else {
			UIAlertController.showAlertWithOk(
				title: .localized("No Certificate"),
				message: .localized("Please go to settings and import a valid certificate"),
				isCancel: true
			)
			return
		}
		let signed = (try? Storage.shared.context.fetch(Signed.fetchRequest())) ?? []
		let imported = (try? Storage.shared.context.fetch(Imported.fetchRequest())) ?? []
		let taken = Set(signed.compactMap(\.identifier) + imported.compactMap(\.identifier))
		let copy = AppCopyRules.next(identifier: identifier, name: app.name ?? "App", taken: taken)

		UIAlertController.showAlertWithCancel(
			title: .localized("Duplicate App?"),
			message: String(format: .localized("Quill signs a second copy named %1$@ (%2$@) that installs next to the original. It starts empty, and some apps refuse to run under another identifier."), copy.name, copy.identifier),
			actions: [
				UIAlertAction(title: .localized("Duplicate"), style: .default) { _ in
					Task { @MainActor in await self._duplicate(app, as: copy, with: certificate) }
				}
			]
		)
	}

	private func _duplicate(_ app: AppInfoPresentable, as copy: (identifier: String, name: String), with certificate: CertificatePair) async {
		guard !isRunning else { return }
		isRunning = true
		defer { isRunning = false }
		do {
			var options: Options
			if let existing = app as? Signed {
				options = CertificateResigner.options(resigning: existing)
			} else {
				options = _options(for: app, certificate: certificate).options
			}
			options.appIdentifier = copy.identifier
			options.appName = copy.name
			options.post_deleteAppAfterSigned = false
			let icon = CustomAppLook.hasSaved(for: app.identifier) ? CustomAppLook.icon(for: app.identifier) : nil
			let signed = try await _sign(app, using: options, icon: icon, with: certificate)
			_report(signed: [signed], failures: [])
		} catch is CancellationError {
		} catch {
			_report(signed: [], failures: [error.localizedDescription])
		}
	}

	/// What the app's own signing screen would start with.
	private func _options(for app: AppInfoPresentable, certificate: CertificatePair) -> (options: Options, icon: UIImage?) {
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

		return (options, icon)
	}

	private func _signImported(_ app: AppInfoPresentable, with certificate: CertificatePair) async throws -> Signed {
		let (options, icon) = _options(for: app, certificate: certificate)
		let signed = try await _sign(app, using: options, icon: icon, with: certificate)
		if options.post_deleteAppAfterSigned { Storage.shared.deleteApp(for: app) }
		return signed
	}

	private func _sign(_ app: AppInfoPresentable, using options: Options, icon: UIImage?, with certificate: CertificatePair) async throws -> Signed {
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

		return try await withCheckedThrowingContinuation { continuation in
			FR.signPackageFile(app, using: options, icon: icon, certificate: certificate, onSigned: { continuation.resume(returning: $0) }) { error in
				if let error { continuation.resume(throwing: error) }
			}
		}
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
