import SwiftUI
import Nuke
import IDeviceSwift
import OSLog
import UserNotifications
import CoreSpotlight

@main
struct QuillApp: App {
	@UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
	@Environment(\.scenePhase) private var scenePhase

	let heartbeat = HeartbeatManager.shared

	@StateObject var downloadManager = DownloadManager.shared
	let storage = Storage.shared

	var body: some Scene {
		WindowGroup {
			VStack(spacing: 0) {
				ProgressHeaderView()
				TabbarView()
					.modifier(_UpdateCertificateSheet())
					.environment(\.managedObjectContext, storage.context)
					.disclosureGroupStyle(QuillDisclosureStyle())
					.onOpenURL { _handleURL($0) }
					.onReceive(ControlLinks.shared.$pending) { url in
						guard let url else { return }
						ControlLinks.shared.pending = nil
						_openControlLink(url)
					}
					.onContinueUserActivity(CSSearchableItemActionType) { activity in
						if let app = SpotlightIndexer.app(for: activity) {
							NotificationRouter.shared.openApp = AnyApp(base: app)
						}
					}
					.transition(.move(edge: .top).combined(with: .opacity))
			}
			.modifier(ProgressHeaderAnimation())
			.onReceive(NotificationCenter.default.publisher(for: .heartbeatInvalidHost)) { _ in
				DispatchQueue.main.async {
					UIAlertController.showAlertWithOk(
						title: "InvalidHostID",
						message: .localized("Your pairing file is invalid and is incompatible with your device, please import a valid pairing file.")
					)
				}
			}
			.task { await GitHubReleases.shared.check(); GitHubReleases.schedule() }
			.task { await SourceUpdateChecker.check() }
			.task {
				// Sunday summaries an earlier version scheduled would otherwise still arrive.
				UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: (0..<4).map { "weekly-summary-\($0)" })
			}
			.task { await CertificateSync.sync() }
			.task { await SourceSync.sync() }
			.task { await RemoteConfig.shared.refresh(force: true) }
			.task { await SourcesViewModel.shared.loadFeatured(SourcesAddView.recommendedSources) }
			.task {
				// Give the first screen and the tunnel a moment before refreshing.
				try? await Task.sleep(nanoseconds: 3_000_000_000)
				await AutoRefresher.shared.refresh(.opened)
				await PairingHealth.check()
			}
			.onChange(of: scenePhase) { phase in
				if phase == .background {
					StarPrompt.cancel()
					WidgetDataWriter.shared.refresh()
					AutoRefresher.shared.scheduleReminders()
					AutoRefresher.schedule()
					GitHubReleases.schedule()
				}
				if phase == .active {
					LoopbackVPN.shared.startIfEnabled()
					Task { await GitHubReleases.shared.check(); GitHubReleases.schedule() }
					Task { await SourceUpdateChecker.check() }
					Task { await CertificateSync.sync() }
					Task { await SourceSync.sync() }
					// A link shared to Quill while it couldn't be opened directly.
					if let link = ShareInbox.take() { RemoteIPAInstaller.confirmAndStart(link) }
					Task { await RemoteConfig.shared.refresh() }
					ClipboardImport.check()
					StarPrompt.schedule()
					Task {
						await AutoRefresher.shared.refresh(.opened)
						await PairingHealth.check()
					}
				}
			}
			.onReceive(NotificationCenter.default.publisher(for: DeviceIdentity.changedNotification)) { _ in
				DispatchQueue.main.async {
					UIAlertController.showAlertWithOk(
						title: .localized("New Device Detected"),
						message: .localized("Quill is running on a different device than before, so it forgot the old device's UDID. Find this device's UDID again from a certificate's page and make sure it's in the certificate's provisioning profile, or apps may fail to install.")
					)
				}
			}
			.onAppear {
				DeviceIdentity.reconcile()
				if let style = UIUserInterfaceStyle(rawValue: UserDefaults.standard.integer(forKey: "Feather.userInterfaceStyle")) {
					UIApplication.topViewController()?.view.window?.overrideUserInterfaceStyle = style
				}

				// Anyone who picked the old purple "Default" moves to the new Quill blue default
				if !UserDefaults.standard.bool(forKey: "Feather.migratedQuillTint") {
					if UserDefaults.standard.string(forKey: "Feather.userTintColor")?.lowercased() == "#848ef9" {
						UserDefaults.standard.removeObject(forKey: "Feather.userTintColor")
					}
					UserDefaults.standard.set(true, forKey: "Feather.migratedQuillTint")
				}
				// Anyone still on the old deep blue default moves to the new Cornflower default
				if !UserDefaults.standard.bool(forKey: "Feather.migratedCornflowerTint") {
					if UserDefaults.standard.string(forKey: "Feather.userTintColor")?.lowercased() == "#1d4ed8" {
						UserDefaults.standard.removeObject(forKey: "Feather.userTintColor")
					}
					UserDefaults.standard.set(true, forKey: "Feather.migratedCornflowerTint")
				}
				UIApplication.topViewController()?.view.window?.tintColor = UIColor(Color(hex: UserDefaults.standard.string(forKey: "Feather.userTintColor") ?? "#5B85F0"))
				UIApplication.topViewController()?.view.window?.tintAdjustmentMode = .normal
				_offerCrashLogsIfNeeded()
				LiveActivityCleanup.endLeftovers()
				WidgetDataWriter.shared.start()
				ExtensionHealth.check()
				TemporaryFiles.removeLeftovers()
				DeletedApps.shared.removeLeftovers()
				// A cold launch can already be active, so onChange never fires.
				StarPrompt.schedule()
			}
		}
	}

	private func _offerCrashLogsIfNeeded() {
		guard DevLog.shared.takeCrashPrompt() else { return }
		DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
			UIAlertController.showAlertWithCancel(
				title: .localized("Quill Closed Unexpectedly"),
				message: .localized("A crash report was saved. You can report it on GitHub, share the logs, or find them later in Settings → Developer Logs."),
				actions: [
					UIAlertAction(title: .localized("Report on GitHub"), style: .default) { _ in
						if let url = DevLog.shared.githubIssueURL() { UIApplication.shared.open(url) }
					},
					UIAlertAction(title: .localized("Share Logs"), style: .default) { _ in
						Task {
							guard let url = await DevLog.shared.exportBundle() else { return }
							await MainActor.run { UIActivityViewController.show(activityItems: [url]) }
						}
					}
				]
			)
		}
	}

	/// A control can run before Quill is on screen, where pickers don't open and the
	/// clipboard can't be read, so wait until it's active.
	private func _openControlLink(_ url: URL) {
		Task { @MainActor in
			for _ in 0..<100 where UIApplication.shared.applicationState != .active {
				try? await Task.sleep(nanoseconds: 50_000_000)
			}
			_handleURL(url, fromControl: true)
		}
	}

	/// `fromControl` is true only for Quill's own controls, never for a link from a website or another app.
	private func _handleURL(_ url: URL, fromControl: Bool = false) {
		// quill:// is the main link. feather:// keeps working for links made before the rename.
		if let scheme = url.scheme?.lowercased(), scheme == "quill" || scheme == "feather" {
			if url.host == "import-certificate" {
				guard
					let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
					let queryItems = components.queryItems
				else {
					return
				}

				func queryValue(_ name: String) -> String? {
					queryItems.first(where: { $0.name == name })?.value?.removingPercentEncoding
				}

				guard
					let p12Base64 = queryValue("p12"),
					let provisionBase64 = queryValue("mobileprovision"),
					let passwordBase64 = queryValue("password"),
					let passwordData = Data(base64Encoded: passwordBase64),
					let password = String(data: passwordData, encoding: .utf8)
				else {
					return
				}

				let generator = UINotificationFeedbackGenerator()
				generator.prepare()

				guard
					let p12URL = FileManager.default.decodeAndWrite(base64: p12Base64, pathComponent: ".p12"),
					let provisionURL = FileManager.default.decodeAndWrite(base64: provisionBase64, pathComponent: ".mobileprovision"),
					FR.checkPasswordForCertificate(for: p12URL, with: password, using: provisionURL)
				else {
					generator.notificationOccurred(.error)
					return
				}

				let decoded = CertificateReader(provisionURL).decoded
				let name = [decoded?.Name, decoded?.TeamName].compactMap { $0 }.first ?? .localized("Unknown")
				UIAlertController.showAlertWithCancel(
					title: .localized("Add Certificate?"),
					message: String(format: .localized("A link wants to add the certificate \"%@\" to Quill. Only add certificates you trust."), name),
					actions: [
						UIAlertAction(title: .localized("Add"), style: .default) { _ in
							FR.handleCertificateFiles(
								p12URL: p12URL,
								provisionURL: provisionURL,
								p12Password: password
							) { error in
								if let error = error {
									UIAlertController.showAlertWithOk(title: .localized("Error"), message: error.localizedDescription)
								} else {
									generator.notificationOccurred(.success)
								}
							}
						}
					]
				)

				return
			}
			// A link sent from the share sheet extension.
			if url.host == "share" {
				_ = ShareInbox.take()
				if let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "url" })?.value,
				   let link = URL(string: value) {
					RemoteIPAInstaller.confirmAndStart(link)
				}
				return
			}
			// Control Center, Lock Screen and Action button controls
			if url.host == "import" {
				NotificationRouter.shared.importIPA = true
				return
			}
			if url.host == "app-updates" {
				NotificationRouter.shared.openLibrary = true
				Task {
					await SourceUpdateChecker.check(force: true)
					await GitHubReleases.shared.check(force: true)
				}
				return
			}
			if url.host == "paste" {
				// Only for the control, not for links from elsewhere.
				guard fromControl else { return }
				// The person tapped the control on purpose, so reading the clipboard here is expected.
				let strings = [UIPasteboard.general.url?.absoluteString, UIPasteboard.general.string].compactMap { $0 }
				ClipboardImport.shared.paste(strings)
				NotificationRouter.shared.openLibrary = true
				return
			}
			if url.host == "sign-latest" {
				let request = Imported.fetchRequest()
				request.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false)]
				request.fetchLimit = 1
				if let latest = (try? Storage.shared.context.fetch(request))?.first {
					NotificationRouter.shared.signApp = AnyApp(base: latest)
				} else {
					NotificationRouter.shared.importIPA = true
				}
				return
			}
			if url.host == "certificates" {
				if let certificate = Storage.shared.getCertificate(for: UserDefaults.standard.integer(forKey: "feather.selectedCert")) {
					NotificationRouter.shared.certificate = certificate
				}
				return
			}
			if url.host == "udid" {
				let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "value" }?.value ?? ""
				AppleIDAccount.receiveDetectedUDID(value)
				return
			}
			if url.host == "export-certificate" {
				guard
					let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
				else {
					return
				}

				let queryItems = components.queryItems?.reduce(into: [String: String]()) { $0[$1.name.lowercased()] = $1.value } ?? [:]
				guard let callbackTemplate = queryItems["callback_template"]?.removingPercentEncoding else { return }

				FR.exportCertificateAndOpenUrl(using: callbackTemplate)
			}
			if let fullPath = url.validatedScheme(after: "/source/") {
				UIAlertController.showAlertWithCancel(
					title: .localized("Add Source?"),
					message: .localized("A link wants to add this source to Quill. Only add sources you trust.") + "\n\n\(fullPath)",
					actions: [
						UIAlertAction(title: .localized("Add"), style: .default) { _ in
							FR.handleSource(fullPath) { }
						}
					]
				)
			}
			if
				let fullPath = url.validatedScheme(after: "/install/"),
				let downloadURL = URL(string: fullPath)
			{
				UIAlertController.showAlertWithCancel(
					title: .localized("Install"),
					message: .localized("Do you want to download and install this file?") + "\n\n\(downloadURL)",
					actions: [
						UIAlertAction(title: .localized("Install"), style: .default) { _ in
							// Download, sign and open the install sheet, like the message promises.
							Task { @MainActor in RemoteIPAInstaller.start(downloadURL) }
						}
					]
				)
			}
		} else {
			if ["ipa", "tipa"].contains(url.pathExtension.lowercased()) {
				// A file opened in place can sit in the other app's folder, and reading it needs this.
				// It isn't only File Provider files (iOS 27 does it for "Open in" too). False just
				// means no access had to be granted.
				let scoped = url.startAccessingSecurityScopedResource()
				// "Sign with Quill": an IPA shared from Safari, Files or another app
				// opens the signing screen as soon as it's imported.
				let signAfter = UserDefaults.standard.object(forKey: "Quill.signAfterOpening") as? Bool ?? true
				FR.handlePackageFile(url, onImported: { imported in
					Task { @MainActor in AutoClean.recordImport(imported.uuid, from: url) }
					guard signAfter else { return }
					NotificationRouter.shared.signApp = AnyApp(base: imported)
				}) { error in
					if scoped { url.stopAccessingSecurityScopedResource() }
					// iOS leaves its own copy behind in Documents/Inbox, which would pile up.
					let inbox = URL.documentsDirectory.appendingPathComponent("Inbox").resolvingSymlinksInPath()
					if error == nil, url.resolvingSymlinksInPath().deletingLastPathComponent().path == inbox.path {
						try? FileManager.default.removeItem(at: url)
					}
				}

				return
			}
		}
	}
}

private struct _UpdateCertificateSheet: ViewModifier {
	@ObservedObject private var updater = QuillUpdater.shared

	func body(content: Content) -> some View {
		content.sheet(isPresented: $updater.needsCertificate) {
			GetCertificateView()
				.presentationDetents([.medium, .large])
				.presentationDragIndicator(.visible)
		}
	}
}

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
	func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) { completionHandler([.banner, .sound, .list]) }
	func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
		let userInfo = response.notification.request.content.userInfo
		Task { @MainActor in
			NotificationRouter.shared.handle(userInfo)
			completionHandler()
		}
	}
	func application(
		_ application: UIApplication,
		didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
	) -> Bool {
		// Here so it also runs for background refreshes, and before the first heartbeat.
		LoopbackVPN.shared.startIfEnabled()
		DevLog.shared.start()
		_configureNavigationBar()
		GitHubReleases.register()
		AutoRefresher.register()
		UNUserNotificationCenter.current().delegate = self
		_createPipeline()
		_createDocumentsDirectories()
		ResetView.clearWorkCache()
		_addDefaultCertificates()
		return true
	}

	private func _configureNavigationBar() {
		guard #unavailable(iOS 26.0) else { return }
		let scrolled = UINavigationBarAppearance()
		scrolled.configureWithDefaultBackground()
		scrolled.shadowColor = .clear
		let top = UINavigationBarAppearance()
		top.configureWithTransparentBackground()
		top.shadowColor = .clear
		let bar = UINavigationBar.appearance()
		bar.standardAppearance = scrolled
		bar.compactAppearance = scrolled
		bar.scrollEdgeAppearance = top
		bar.compactScrollEdgeAppearance = top
	}

	private func _createPipeline() {
		DataLoader.sharedUrlCache.diskCapacity = 0

		let pipeline = ImagePipeline {
			let dataLoader: DataLoader = {
				let config = URLSessionConfiguration.default
				config.urlCache = nil
				return DataLoader(configuration: config)
			}()
			let dataCache = try? DataCache(name: "thewonderofyou.Feather.datacache")
			let imageCache = Nuke.ImageCache()
			dataCache?.sizeLimit = 500 * 1024 * 1024
			imageCache.costLimit = 100 * 1024 * 1024
			$0.dataCache = dataCache
			$0.imageCache = imageCache
			$0.dataLoader = dataLoader
			$0.dataCachePolicy = .automatic
			$0.isStoringPreviewsInMemoryCache = false
		}

		ImagePipeline.shared = pipeline
	}

	private func _createDocumentsDirectories() {
		let fileManager = FileManager.default

		let directories: [URL] = [
			fileManager.archives,
			fileManager.certificates,
			fileManager.signed,
			fileManager.unsigned
		]

		for url in directories {
			try? fileManager.createDirectoryIfNeeded(at: url)
		}
	}

	private func _addDefaultCertificates() {
		guard
			UserDefaults.standard.bool(forKey: "feather.didImportDefaultCertificates") == false,
			let signingAssetsURL = Bundle.main.url(forResource: "signing-assets", withExtension: nil)
		else {
			return
		}

		do {
			let folderContents = try FileManager.default.contentsOfDirectory(
				at: signingAssetsURL,
				includingPropertiesForKeys: nil,
				options: .skipsHiddenFiles
			)

			for folderURL in folderContents {
				guard folderURL.hasDirectoryPath else { continue }

				let certName = folderURL.lastPathComponent

				let p12Url = folderURL.appendingPathComponent("cert.p12")
				let provisionUrl = folderURL.appendingPathComponent("cert.mobileprovision")
				let passwordUrl = folderURL.appendingPathComponent("cert.txt")

				guard
					FileManager.default.fileExists(atPath: p12Url.path),
					FileManager.default.fileExists(atPath: provisionUrl.path),
					FileManager.default.fileExists(atPath: passwordUrl.path)
				else {
					Logger.misc.warning("Skipping \(certName): missing required files")
					continue
				}

				let password = try String(contentsOf: passwordUrl, encoding: .utf8)

				FR.handleCertificateFiles(
					p12URL: p12Url,
					provisionURL: provisionUrl,
					p12Password: password,
					certificateName: certName,
					isDefault: true
				) { _ in
				}
			}
			UserDefaults.standard.set(true, forKey: "feather.didImportDefaultCertificates")
		} catch {
			Logger.misc.error("Failed to list signing-assets: \(error)")
		}
	}
}
