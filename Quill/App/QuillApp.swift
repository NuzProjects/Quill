import SwiftUI
import IDeviceSwift
import UserNotifications
import CoreSpotlight

@main
struct QuillApp: App {
	@UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
	@Environment(\.scenePhase) private var scenePhase

	let heartbeat = HeartbeatManager.shared

	let storage = Storage.shared

	var body: some Scene {
		WindowGroup {
			VStack(spacing: 0) {
				ProgressHeaderView()
				TabbarView()
					.modifier(_UpdateCertificateSheet())
					.environment(\.managedObjectContext, storage.context)
					.disclosureGroupStyle(QuillDisclosureStyle())
					.onOpenURL { LinkHandler.open($0) }
					.onReceive(ControlLinks.shared.$pending) { url in
						guard let url else { return }
						ControlLinks.shared.pending = nil
						LinkHandler.openFromControl(url)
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
