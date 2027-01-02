import Foundation.NSURL
import UIKit.UIImage
import ZsignC
import NimbleJSON
import AltSourceKit
import IDeviceSwift

enum FR {
	static func handlePackageFile(
		_ ipa: URL,
		download: Download? = nil,
		sourceProvenance: SourceAppProvenance? = nil,
		replacingImport: String? = nil,
		progressID: UUID? = nil,
		completion: @escaping (Result<Imported, Error>) -> Void
	) {
		Task.detached {
			let importID = await MainActor.run { progressID ?? (download == nil ? ImportProgress.shared.begin(ipa.lastPathComponent) : nil) }
			let handler = AppFileHandler(
				file: ipa,
				download: download,
				sourceProvenance: sourceProvenance,
				progressID: importID
			)

			do {
				try await handler.copy()
				await ImportProgress.shared.update(importID, fraction: 0.1)
				try await handler.extract()
				if let payload = handler.uniqueWorkDirPayload, let directory = FileManager.default.getPath(in: payload, for: "app") {
					let name = Bundle(url: directory)?.name
					let icon = iconTest(directory)
					await MainActor.run {
						ImportProgress.shared.update(importID, fraction: 0.85, name: name, icon: icon)
						download?.displayName = name; download?.appIcon = icon
					}
				}
				try await handler.move()
				try await handler.addToDatabase(replacing: replacingImport)
				try? await handler.clean()
				await MainActor.run {
					guard let imported = Storage.shared.importedApp(withUUID: handler.resultUUID) else {
						ImportProgress.shared.finish(importID, success: false)
						completion(.failure(ReleaseError.invalidApp))
						return
					}
					ImportProgress.shared.finish(importID, success: true)
					completion(.success(imported))
				}
			} catch {
				try? await handler.clean()
				try? FileManager.default.removeItem(at: FileManager.default.unsigned(handler.resultUUID))
				DevLog.shared.error(error, while: "Importing \(ipa.lastPathComponent)", category: "Import")
				await MainActor.run {
					ImportProgress.shared.finish(importID, success: false)
					completion(.failure(error))
				}
			}
		}
	}

	/// Imports an app and returns its Library entry.
	@MainActor
	static func importPackage(
		_ ipa: URL,
		sourceProvenance: SourceAppProvenance? = nil,
		replacingImport: String? = nil,
		progressID: UUID? = nil
	) async throws -> Imported {
		try await withCheckedThrowingContinuation { continuation in
			handlePackageFile(ipa, sourceProvenance: sourceProvenance, replacingImport: replacingImport, progressID: progressID) {
				continuation.resume(with: $0)
			}
		}
	}

	static func signPackageFile(
		_ app: AppInfoPresentable,
		using options: Options,
		icon: UIImage?,
		certificate: CertificatePair?,
		completion: @escaping (Result<Signed, Error>) -> Void
	) {
		Task.detached {
			let appDirectory = await MainActor.run { Storage.shared.getAppDirectory(for: app) }
			let appIcon = appDirectory.flatMap { iconTest($0) }
			let megabytes = appDirectory.map { SigningProgress.megabytes(of: $0) } ?? 0
			let job = await MainActor.run { SigningProgress.shared.begin(name: app.name ?? "App", icon: appIcon, megabytes: megabytes) }
			let handler = SigningHandler(app: app, options: options, progressID: job)
			handler.appCertificate = certificate
			handler.appIcon = icon

			do {
				if options.signingOption == .default {
					try await MainActor.run { try SigningFileHandlerError.check(certificate) }
				}
				try await handler.copy()
				if await SigningProgress.shared.isCancelled(job) { throw CancellationError() }
				await SigningProgress.shared.stage(job, .preparing)
				try await handler.modify()
				try? await handler.clean()
				await MainActor.run {
					guard let signed = Storage.shared.signedApp(withUUID: handler.resultUUID) else {
						SigningProgress.shared.finish(job, success: false, reason: ReleaseError.invalidApp.localizedDescription)
						completion(.failure(ReleaseError.invalidApp))
						return
					}
					if SigningProgress.shared.isCancelled(job) {
						Storage.shared.deleteApp(for: signed)
						completion(.failure(CancellationError()))
						return
					}
					SigningProgress.shared.finish(job, success: true)
					DevLog.shared.log(.info, "Signed \(app.name ?? "app") \(app.version ?? "")", category: "Signing")
					AutoClean.recordSigned(signed.uuid, from: app)
					completion(.success(signed))
				}
			} catch {
				try? await handler.clean()
				try? FileManager.default.removeItem(at: FileManager.default.signed(handler.resultUUID))
				if !(error is CancellationError) {
					DevLog.shared.error(error, while: "Signing \(app.name ?? "app") (\(app.identifier ?? "?"))", category: "Signing")
				}
				await MainActor.run {
					SigningProgress.shared.finish(job, success: false, reason: error.localizedDescription)
					completion(.failure(error))
				}
			}
		}
	}

	/// Signs an app and returns the signed copy's Library entry.
	@MainActor
	static func signPackage(
		_ app: AppInfoPresentable,
		using options: Options,
		icon: UIImage?,
		certificate: CertificatePair?
	) async throws -> Signed {
		try await withCheckedThrowingContinuation { continuation in
			signPackageFile(app, using: options, icon: icon, certificate: certificate) {
				continuation.resume(with: $0)
			}
		}
	}

	static func handleCertificateFiles(
		p12URL: URL,
		provisionURL: URL,
		p12Password: String,
		certificateName: String = "",
		isDefault: Bool = false,
		completion: @escaping (Error?) -> Void
	) {
		Task.detached {
			let handler = CertificateFileHandler(
				key: p12URL,
				provision: provisionURL,
				password: p12Password,
				nickname: certificateName.isEmpty ? nil : certificateName,
				isDefault: isDefault
			)

			do {
				try await handler.copy()
				try await handler.addToDatabase()
				await MainActor.run {
					completion(nil)
				}
			} catch {
				DevLog.shared.error(error, while: "Importing certificate", category: "Certificates")
				await MainActor.run {
					completion(error)
				}
			}
		}
	}

	static func checkPasswordForCertificate(
		for key: URL,
		with password: String,
		using provision: URL
	) -> Bool {
		defer {
			password_check_fix_free(provision.path)
		}

		password_check_fix(provision.path)

		if (!p12_password_check(key.path, password)) {
			return false
		}

		return true
	}

	static func movePairing(_ url: URL) {
		let fileManager = FileManager.default
		let dest = URL.documentsDirectory.appendingPathComponent("pairingFile.plist")

		try? fileManager.removeFileIfNeeded(at: dest)

		try? fileManager.copyItem(at: url, to: dest)

		HeartbeatManager.shared.start(true)
	}

	static func downloadSSLCertificates(
		from urlString: String,
		completion: @escaping (Bool) -> Void
	) {
		let generator = UINotificationFeedbackGenerator()
		generator.prepare()

		NBFetchService().fetch(from: urlString) { (result: Result<ServerView.ServerPackModel, Error>) in
			switch result {
			case .success(let pack):
				do {
					try pack.save()
					generator.notificationOccurred(.success)
					completion(true)
				} catch {
					completion(false)
				}
			case .failure(_):
				completion(false)
			}
		}
	}

	static func handleSource(
		_ urlString: String,
		completion: @escaping () -> Void
	) {
		let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
		guard let url = URL(string: trimmed), url.scheme != nil else {
			DispatchQueue.main.async {
				UIAlertController.showAlertWithOk(title: .localized("Error"), message: .localized("That isn't a valid source URL. Check it starts with https:// and try again."))
			}
			return
		}

		NBFetchService().fetch<ASRepository>(from: url) { (result: Result<ASRepository, Error>) in
			DispatchQueue.main.async {
			switch result {
			case .success(let data):
				let id = data.id ?? url.absoluteString

				if !Storage.shared.sourceExists(id) {
					Storage.shared.addSource(url, repository: data, id: id) { _ in
						completion()
					}
				} else {
					UIAlertController.showAlertWithOk(title: .localized("Error"), message: .localized("Repository already added."))
				}
			case .failure(let error):
				UIAlertController.showAlertWithOk(title: .localized("Error"), message: error.localizedDescription)
			}
			}
		}
	}

	static func exportCertificateAndOpenUrl(using template: String) {
		func performExport(for certificate: CertificatePair) {
			guard
				let certificateKeyFile = Storage.shared.getFile(.certificate, from: certificate),
				let certificateKeyFileData = try? Data(contentsOf: certificateKeyFile)
			else {
				return
			}

			let base64encodedCert = certificateKeyFileData.base64EncodedString()

			var allowedQueryParamAndKey = NSCharacterSet.urlQueryAllowed
			allowedQueryParamAndKey.remove(charactersIn: ";/?:@&=+$, ")

			guard let encodedCert = base64encodedCert.addingPercentEncoding(withAllowedCharacters: allowedQueryParamAndKey) else {
				return
			}

			let urlStr = template
				.replacingOccurrences(of: "$(BASE64_CERT)", with: encodedCert)
				.replacingOccurrences(of: "$(PASSWORD)", with: (certificate.password ?? "").addingPercentEncoding(withAllowedCharacters: allowedQueryParamAndKey) ?? "")

			guard let callbackUrl = URL(string: urlStr) else {
				return
			}

			UIApplication.shared.open(callbackUrl)
		}

		let scheme = template.split(separator: ":", maxSplits: 1).first.map { $0.lowercased() } ?? ""
		let blockedSchemes: Set<String> = ["http", "https", "javascript", "data", "file", "ftp", "ws", "wss", "about", "blob", "itms-services", "feather", "quill", "mailto", "sms", "tel",
			// Browsers, treated the same as http.
			"googlechrome", "googlechromes", "googlechrome-x-callback", "firefox", "firefox-focus", "brave", "microsoft-edge",
			"microsoft-edge-http", "microsoft-edge-https", "opera-http", "opera-https", "touch-http", "touch-https", "ddgquicklink",
			"x-safari-http", "x-safari-https", "x-web-search", "com-apple-mobilesafari-tab", "dolphin", "onionhttp", "onionhttps"]
		guard
			!scheme.isEmpty,
			scheme.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "+" || $0 == "-" || $0 == "." }),
			!blockedSchemes.contains(scheme)
		else {
			DevLog.shared.log(.warning, "Blocked a certificate export to \(scheme.isEmpty ? "an invalid address" : scheme)", category: "Certificates")
			DispatchQueue.main.async {
				UIAlertController.showAlertWithOk(
					title: .localized("Export Blocked"),
					message: .localized("A link tried to send your certificate somewhere other than an app. Quill only exports certificates to other apps.")
				)
			}
			return
		}

		let certificates = Storage.shared.getAllCertificates()
		guard !certificates.isEmpty else { return }

		DispatchQueue.main.async {
			var selectionActions: [UIAlertAction] = []

			for cert in certificates {
				var title: String
				let decoded = Storage.shared.getProvisionFileDecoded(for: cert)

				title = cert.nickname ?? decoded?.Name ?? AppleIDAccount.marker(for: cert)?.displayName ?? .localized("Unknown")

				if let getTaskAllow = decoded?.Entitlements?["get-task-allow"]?.value as? Bool, getTaskAllow == true {
					title = "🐞 \(title)"
				}

				let selectAction = UIAlertAction(title: title, style: .default) { _ in
					performExport(for: cert)
				}
				selectionActions.append(selectAction)
			}

			UIAlertController.showAlertWithCancel(
				title: .localized("Export Certificate"),
				message: String(format: .localized("An app using \"%@://\" is asking for your certificate and its password. It will be able to sign apps with your certificate. Only continue if you started this from an app you trust."), scheme),
				style: .alert,
				actions: selectionActions
			)
		}
	}
}
