import SwiftUI
import NimbleViews
import Nuke
import CoreData

/// The reset sections. Shown at the bottom of Settings → Data.
struct ResetView: View {
	var body: some View {
		Group {
			_cache()
			_coredata()
			_all()
		}
	}

	private func _cacheSize() -> String {
		var totalCacheSize = URLCache.shared.currentDiskUsage
		if let nukeCache = ImagePipeline.shared.configuration.dataCache as? DataCache {
			totalCacheSize += nukeCache.totalSize
		}
		return "\(ByteCountFormatter.string(fromByteCount: Int64(totalCacheSize), countStyle: .file))"
	}

	static func resetAlert(
		title: String,
		message: String = "",
		restart: Bool = false,
		action: @escaping () -> Void
	) {
		let action = UIAlertAction(
			title: .localized("Proceed"),
			style: .destructive
		) { _ in
			action()
			if restart {
				UIApplication.shared.suspend()
			} else {
				UINotificationFeedbackGenerator().notificationOccurred(.success)
			}
		}

		let style: UIAlertController.Style = UIDevice.current.userInterfaceIdiom == .pad
			? .alert
			: .actionSheet

		var msg = ""
		if !message.isEmpty { msg = message + "\n" }
		msg.append(.localized("This action cannot be undone. Would you like to proceed?"))
		if restart { msg.append("\n\n" + String.localized("Quill will close to finish. Open it again from the Home Screen.")) }

		UIAlertController.showAlertWithCancel(
			title: title,
			message: msg,
			style: style,
			actions: [action]
		)
	}
}

extension ResetView {
	@ViewBuilder
	private func _cache() -> some View {
		Section {
			Button(.localized("Reset Work Cache"), systemImage: "xmark.rectangle.portrait") {
				Self.resetAlert(title: .localized("Reset Work Cache")) {
					Self.clearWorkCache()
				}
			}

			Button(.localized("Reset Network Cache"), systemImage: "xmark.rectangle.portrait") {
				Self.resetAlert(
					title: .localized("Reset Network Cache"),
					message: _cacheSize()
				) {
					Self.clearNetworkCache()
				}
			}
		}
	}

	@ViewBuilder
	private func _coredata() -> some View {
		Section {
			Button(.localized("Reset Sources"), systemImage: "xmark.circle") {
				Self.resetAlert(
					title: .localized("Reset Sources"),
					message: UserDefaults.standard.bool(forKey: SourceSync.enabledKey) ? .localized("iCloud source sync will be turned off.") : ""
				) {
					Self.resetSources()
				}
			}

			Button(.localized("Reset Signed Apps"), systemImage: "xmark.circle") {
				Self.resetAlert(
					title: .localized("Reset Signed Apps")
				) {
					Self.deleteSignedApps()
				}
			}

			Button(.localized("Reset Imported Apps"), systemImage: "xmark.circle") {
				Self.resetAlert(
					title: .localized("Reset Imported Apps")
				) {
					Self.deleteImportedApps()
				}
			}

			Button(.localized("Reset Certificates"), systemImage: "xmark.circle") {
				Self.resetAlert(
					title: .localized("Reset Certificates"),
					message: UserDefaults.standard.bool(forKey: CertificateSync.enabledKey) ? .localized("iCloud certificate sync will be turned off.") : ""
				) {
					Self.resetCertificates()
				}
			}
		}
	}

	@ViewBuilder
	private func _all() -> some View {
		Section {
			Button(.localized("Reset Settings"), systemImage: "xmark.octagon") {
				Self.resetAlert(title: .localized("Reset Settings"), restart: true) {
					Self.resetUserDefaults()
				}
			}

			Button(.localized("Reset All"), systemImage: "xmark.octagon") {
				Self.resetAlert(title: .localized("Reset All"), restart: true) {
					Self.resetAll()
				}
			}
		}
		.foregroundStyle(.red)
	}
}

extension ResetView {
	/// Empties the temporary folder. A big import left behind can be thousands of files, and this
	/// runs at launch, so they're moved aside at once and deleted in the background.
	static func clearWorkCache() {
		let fileManager = FileManager.default
		let tmpDirectory = fileManager.temporaryDirectory
		guard let items = try? fileManager.contentsOfDirectory(at: tmpDirectory, includingPropertiesForKeys: nil), !items.isEmpty else { return }

		let trash = tmpDirectory.appendingPathComponent("QuillTrash_\(UUID().uuidString)", isDirectory: true)
		try? fileManager.createDirectory(at: trash, withIntermediateDirectories: true)
		for item in items {
			do { try fileManager.moveItem(at: item, to: trash.appendingPathComponent(item.lastPathComponent)) }
			catch { try? fileManager.removeItem(at: item) }
		}
		DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: trash) }
	}

	static func clearNetworkCache() {
		URLCache.shared.removeAllCachedResponses()
		HTTPCookieStorage.shared.removeCookies(since: Date.distantPast)

		if let dataCache = ImagePipeline.shared.configuration.dataCache as? DataCache {
			dataCache.removeAll()
		}

		if let imageCache = ImagePipeline.shared.configuration.imageCache as? Nuke.ImageCache {
			imageCache.removeAll()
		}
	}

	static func resetSources() {
		// Otherwise the next sync would put them straight back.
		UserDefaults.standard.set(false, forKey: SourceSync.enabledKey)
		Storage.shared.clearContext(request: AltSource.fetchRequest())
	}

	static func deleteSignedApps() {
		Task { @MainActor in DeletedApps.shared.discard() }
		Storage.shared.deleteSourceMetadata(kind: .signed)
		Storage.shared.clearContext(request: Signed.fetchRequest())
		try? FileManager.default.removeFileIfNeeded(at: FileManager.default.signed)
	}

	static func deleteImportedApps() {
		Task { @MainActor in DeletedApps.shared.discard() }
		Storage.shared.deleteSourceMetadata(kind: .imported)
		Storage.shared.clearContext(request: Imported.fetchRequest())
		try? FileManager.default.removeFileIfNeeded(at: FileManager.default.unsigned)
	}

	static func resetCertificates(resetAll: Bool = false) {
		if !resetAll { UserDefaults.standard.set(0, forKey: "feather.selectedCert") }
		// Otherwise the next sync would put them straight back.
		UserDefaults.standard.set(false, forKey: CertificateSync.enabledKey)
		// Apple ID passwords and sessions are kept in the keychain, not with the files.
		for uuid in Storage.shared.getAllCertificates().compactMap(\.uuid) {
			AppleIDAccount.forget(uuid: uuid)
		}
		Storage.shared.clearContext(request: CertificatePair.fetchRequest())
		try? FileManager.default.removeFileIfNeeded(at: FileManager.default.certificates)
		Task { @MainActor in CertificateExpiry.refresh() }
	}

	static func resetUserDefaults() {
		UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
	}

	static func resetAll() {
		clearWorkCache()
		clearNetworkCache()
		resetSources()
		deleteSignedApps()
		deleteImportedApps()
		resetCertificates(resetAll: true)
		resetUserDefaults()
	}
}
