import BackgroundTasks
import CoreData
import IDeviceSwift
import NimbleExtensions
import UIKit
import UserNotifications

/// Re-signs and reinstalls apps before they expire.
///
/// Only the idevice method can install without a tap, and only while the loopback VPN is up.
/// With the Server method iOS always asks, so Quill reminds you and does the rest once you're in the app.
/// iOS also decides when background tasks run, so every app gets a reminder a day before it expires.
@MainActor
final class AutoRefresher: ObservableObject {
	static let shared = AutoRefresher()
	static let taskID = "dev.madebynuz.dev.feather.auto-refresh"

	enum Trigger {
		/// iOS woke Quill: nothing can be shown or tapped.
		case background
		/// Quill was opened: install quietly if possible, otherwise ask first.
		case opened
		/// The person tapped Refresh, a reminder or ran the Shortcut.
		case asked
	}

	struct Item: Identifiable {
		let identifier: String
		let name: String
		/// The newest signed copy in the Library.
		let app: Signed
		let installedExpiry: Date
		let copyExpiry: Date
		var id: String { identifier }
		var isQuill: Bool { identifier == Bundle.main.bundleIdentifier }
	}

	enum Failure: LocalizedError {
		case noCertificate
		case notInstalled

		var errorDescription: String? {
			switch self {
			case .noCertificate: return .localized("No certificate would make it last longer. Add a new certificate, or sign in with your Apple ID again.")
			case .notInstalled: return .localized("iOS didn't finish installing it.")
			}
		}
	}

	@Published private(set) var isRunning = false

	private let _reminderPrefix = "auto-refresh-"
	private let _promptedKey = "Quill.autoRefresh.prompted"
	private let _notifiedKey = "Quill.autoRefresh.notified"

	private init() {}

	// MARK: What's installed

	/// When a signed copy stops opening: its embedded profile, else its certificate.
	static func expiry(of app: Signed) -> Date? {
		if
			let directory = Storage.shared.getAppDirectory(for: app),
			let profile = try? Data(contentsOf: directory.appendingPathComponent("embedded.mobileprovision")),
			let date = profileExpiration(of: profile)
		{
			return date
		}
		return app.certificate?.expiration
	}

	/// The running copy of Quill knows its own date better than anything remembered.
	static let quillExpiry: Date? = {
		guard
			let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
			let profile = try? Data(contentsOf: url)
		else { return nil }
		return profileExpiration(of: profile)
	}()

	/// The newest signed copy of every app, soonest to expire first.
	func items() -> [Item] {
		let request = Signed.fetchRequest()
		request.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false)]
		var seen = Set<String>()
		return ((try? Storage.shared.context.fetch(request)) ?? []).compactMap { app -> Item? in
			guard
				let identifier = app.identifier,
				seen.insert(identifier).inserted,
				let copy = Self.expiry(of: app)
			else { return nil }
			let installed = (identifier == Bundle.main.bundleIdentifier ? Self.quillExpiry : nil)
				?? RefreshStore.installedExpiry(identifier)
				?? copy
			return Item(identifier: identifier, name: app.name ?? .localized("Unknown"), app: app, installedExpiry: installed, copyExpiry: copy)
		}
		.sorted { $0.installedExpiry < $1.installedExpiry }
	}

	/// An installed app that stops opening soon, or just has.
	struct Expiring {
		let identifier: String
		let name: String
		let expiry: Date
	}

	/// Soonest first. `apps` must be newest first. Reads only remembered dates, so it's cheap enough to draw from.
	func expiring(among apps: [Signed]) -> [Expiring] {
		let quill = Bundle.main.bundleIdentifier ?? ""
		var seen = Set<String>()
		var found = apps.compactMap { app -> Expiring? in
			guard
				let identifier = app.identifier,
				seen.insert(identifier).inserted,
				RefreshStore.isIncluded(identifier),
				let expiry = (identifier == quill ? Self.quillExpiry : nil) ?? RefreshStore.installedExpiry(identifier)
			else { return nil }
			return Expiring(identifier: identifier, name: app.name ?? .localized("Unknown"), expiry: expiry)
		}
		if !seen.contains(quill), let expiry = Self.quillExpiry {
			found.append(Expiring(identifier: quill, name: "Quill", expiry: expiry))
		}
		return found
			.filter { RefreshRules.shouldWarn($0.expiry) }
			.sorted { $0.expiry < $1.expiry }
	}

	/// Included apps that need refreshing now. Quill goes last, because installing it closes it.
	private func _due() -> [Item] {
		let due = items().filter {
			RefreshStore.isIncluded($0.identifier) && RefreshRules.isDue($0.installedExpiry, leadDays: RefreshStore.leadDays)
		}
		return due.filter { !$0.isQuill } + due.filter(\.isQuill)
	}

	/// Called for every finished install, whether or not auto-refresh is on.
	func recordInstalled(_ app: AppInfoPresentable) {
		guard let signed = app as? Signed, let identifier = signed.identifier, let expiry = Self.expiry(of: signed) else { return }
		RefreshStore.recordInstalled(identifier, expiry: expiry)
		scheduleReminders()
		objectWillChange.send()
	}

	// MARK: Refreshing

	private var _usesDevice: Bool { UserDefaults.standard.integer(forKey: "Feather.installationMethod") == 1 }

	/// `identifiers` limits the refresh to those apps.
	func refresh(_ trigger: Trigger, only identifiers: Set<String>? = nil) async {
		guard RefreshStore.isEnabled || trigger == .asked, !isRunning, !CertificateResigner.shared.isRunning else { return }
		var due = _due()
		if let identifiers {
			// Asked from the Library's warning, which looks further ahead than a short lead time.
			due = items().filter { identifiers.contains($0.identifier) }
			due = due.filter { !$0.isQuill } + due.filter(\.isQuill)
		}
		if trigger != .asked {
			// Apps nothing can extend are left to the reminders and certificate warnings.
			due = due.filter {
				RefreshRules.canRetry(lastFailure: RefreshStore.lastFailure($0.identifier))
					&& (_isSignedAhead($0) || _certificate(for: $0) != nil)
			}
		}
		guard !due.isEmpty else {
			scheduleReminders()
			return
		}

		let quietly = _usesDevice && VPNConnector.isTunnelUp()
		var askAboutQuill = false
		// Asked at the end: a tap on Refresh is ignored while a refresh is still running.
		defer { if askAboutQuill { _ask(1) } }
		switch trigger {
		case .background:
			guard quietly else { return await _notifyWaiting(due) }
		case .opened:
			// Never install over Quill, or show an install prompt, without being asked.
			guard quietly else { return _ask(due.count) }
			askAboutQuill = due.contains(where: \.isQuill)
			due.removeAll(where: \.isQuill)
			guard !due.isEmpty else { return }
		case .asked:
			// Already being handled, so don't also ask on the next activation.
			UserDefaults.standard.set(Date(), forKey: _promptedKey)
		}

		isRunning = true
		defer {
			isRunning = false
			scheduleReminders()
		}

		if _usesDevice {
			do { try await VPNConnector.ensureConnected() }
			catch {
				UIAlertController.showAlertWithOk(title: .localized("Couldn't Refresh"), message: error.localizedDescription)
				return
			}
		}

		var refreshed: [String] = []
		var toInstall: [Signed] = []
		var failures: [String] = []
		for item in due {
			if Task.isCancelled { break }
			guard item.app.managedObjectContext != nil else { continue }
			do {
				let app = try await _renewed(item)
				if _usesDevice {
					try await _install(app)
					refreshed.append(item.name)
				} else {
					toInstall.append(app)
				}
			} catch is CancellationError {
				break
			} catch {
				RefreshStore.recordFailure(item.identifier)
				DevLog.shared.error(error, while: "Refreshing \(item.name)", category: "Refresh")
				failures.append("\(item.name): \(error.localizedDescription)")
			}
		}

		if !toInstall.isEmpty {
			NotificationRouter.shared.openLibrary = true
			CertificateResigner.shared.queueInstalls(toInstall)
		}

		if UIApplication.shared.applicationState == .background {
			if !refreshed.isEmpty {
				await _post("done", title: .localized("Apps Refreshed"), body: refreshed.joined(separator: ", "), refreshOnTap: false)
			}
			if !failures.isEmpty {
				await _post("failed", title: .localized("Some Apps Weren't Refreshed"), body: failures.joined(separator: "\n"))
			}
		} else if !failures.isEmpty {
			if PairingHealth.isRefused {
				PairingHealth.offer()
			} else {
				UIAlertController.showAlertWithOk(title: .localized("Some Apps Weren't Refreshed"), message: failures.joined(separator: "\n\n"))
			}
		}
	}

	/// The copy to install: one already signed for longer, or a fresh signature.
	private func _renewed(_ item: Item) async throws -> Signed {
		if _isSignedAhead(item) { return item.app }
		guard let certificate = _certificate(for: item) else { throw Failure.noCertificate }
		return try await CertificateResigner.shared.resign(item.app, with: certificate)
	}

	/// Signed for longer already, for example when the last install was cancelled.
	private func _isSignedAhead(_ item: Item) -> Bool {
		RefreshRules.extends(item.copyExpiry, beyond: item.installedExpiry)
			&& !RefreshRules.isDue(item.copyExpiry, leadDays: RefreshStore.leadDays)
			&& item.app.certificate?.revoked != true
	}

	/// The app's own certificate if it lasts longer, else another one from the same team, so iOS
	/// accepts it over the installed copy and the app keeps its data.
	private func _certificate(for item: Item) -> CertificatePair? {
		func lasts(_ certificate: CertificatePair) -> Bool {
			guard UpdateResigner.usable(certificate) != nil else { return false }
			// An Apple ID gets a new 7 day profile while signing.
			if AppleIDAccount.isAppleID(certificate) {
				return RefreshRules.extends(Date().addingTimeInterval(7 * 86400), beyond: item.installedExpiry)
			}
			guard let expiration = certificate.expiration else { return false }
			return RefreshRules.extends(expiration, beyond: item.installedExpiry)
		}
		func team(_ certificate: CertificatePair) -> String? {
			AppleIDAccount.marker(for: certificate)?.teamID
				?? Storage.shared.getProvisionFileDecoded(for: certificate)?.TeamIdentifier.first
		}
		guard let current = item.app.certificate else { return nil }
		if lasts(current) { return current }
		guard let currentTeam = team(current) else { return nil }
		return Storage.shared.getAllCertificates()
			.filter { lasts($0) && team($0) == currentTeam && AppCompatibility.deviceIsListed(in: $0) != false }
			.max { ($0.expiration ?? .distantPast) < ($1.expiration ?? .distantPast) }
	}

	/// Installs over the idevice tunnel without the install sheet.
	private func _install(_ app: Signed) async throws {
		let isQuill = app.identifier == Bundle.main.bundleIdentifier
		let viewModel = InstallerStatusViewModel(isIdevice: true)
		#if !targetEnvironment(macCatalyst)
		BackgroundAudioManager.shared.start(for: .refresh)
		defer { BackgroundAudioManager.shared.stop(for: .refresh) }
		#endif
		let archive = ArchiveHandler(app: app, viewModel: viewModel)
		try await archive.move()
		let package = try await archive.archive()
		defer { try? FileManager.default.removeItem(at: package.deletingLastPathComponent()) }
		// Installing Quill ends this process, so it's written down first.
		if isQuill { recordInstalled(app) }
		let proxy = await InstallationProxy(viewModel: viewModel)
		do { try await proxy.install(at: package, suspend: isQuill) }
		catch { throw await PairingHealth.diagnose(error) }
		if case .broken(let error) = viewModel.status { throw error }
		if case .completed(.failure(let error)) = viewModel.status { throw error }
		recordInstalled(app)
	}

	private func _ask(_ count: Int) {
		if let last = UserDefaults.standard.object(forKey: _promptedKey) as? Date, Date().timeIntervalSince(last) < 12 * 60 * 60 { return }
		UserDefaults.standard.set(Date(), forKey: _promptedKey)
		UIAlertController.showAlert(
			title: .localized("Refresh Apps?"),
			message: count == 1
				? .localized("1 app expires soon.")
				: .localized("%lld apps expire soon.", arguments: count),
			actions: [
				UIAlertAction(title: .localized("Refresh"), style: .default) { _ in
					Task { @MainActor in await AutoRefresher.shared.refresh(.asked) }
				},
				UIAlertAction(title: .localized("Later"), style: .cancel)
			]
		)
	}

	// MARK: Notifications

	/// One reminder per app, a day before it expires. iOS delivers these even if Quill never wakes.
	func scheduleReminders() {
		let center = UNUserNotificationCenter.current()
		let prefix = _reminderPrefix + "reminder-"
		var reminders: [(String, String, Date)] = []
		if RefreshStore.isEnabled {
			let all = items()
			reminders = all.filter { RefreshStore.isIncluded($0.identifier) }
				.map { ($0.identifier, $0.name, $0.installedExpiry) }
			let bundle = Bundle.main.bundleIdentifier ?? ""
			if !all.contains(where: \.isQuill), let expiry = Self.quillExpiry {
				reminders.append((bundle, "Quill", expiry))
			}
		}
		center.getPendingNotificationRequests { requests in
			center.removePendingNotificationRequests(withIdentifiers: requests.map(\.identifier).filter { $0.hasPrefix(prefix) })
			// iOS keeps at most 64 pending notifications per app.
			for (identifier, name, expiry) in reminders.sorted(by: { $0.2 < $1.2 }).prefix(30) {
				guard let fire = RefreshRules.reminderDate(for: expiry) else { continue }
				let content = UNMutableNotificationContent()
				content.title = .localized("%@ expires tomorrow", arguments: name)
				content.body = .localized("Tap to refresh it.")
				content.sound = .default
				content.userInfo = ["autoRefresh": true]
				let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
				center.add(UNNotificationRequest(identifier: prefix + identifier, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
			}
		}
	}

	/// At most once a day while apps are waiting for a tap or the tunnel.
	private func _notifyWaiting(_ due: [Item]) async {
		if let last = UserDefaults.standard.object(forKey: _notifiedKey) as? Date, Date().timeIntervalSince(last) < 24 * 60 * 60 { return }
		UserDefaults.standard.set(Date(), forKey: _notifiedKey)
		await _post(
			"waiting",
			title: due.count == 1
				? .localized("%@ expires soon", arguments: due[0].name)
				: .localized("%lld apps expire soon", arguments: due.count),
			body: _usesDevice
				? .localized("Connect your VPN, or tap to refresh in Quill.")
				: .localized("Tap to refresh in Quill.")
		)
	}

	private func _post(_ id: String, title: String, body: String, refreshOnTap: Bool = true) async {
		let content = UNMutableNotificationContent()
		content.title = title
		content.body = body
		content.sound = .default
		if refreshOnTap { content.userInfo = ["autoRefresh": true] }
		try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: _reminderPrefix + id, content: content, trigger: nil))
	}

	// MARK: Background task

	static func register() {
		BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
			let work = Task { @MainActor in
				schedule()
				await shared.refresh(.background)
				task.setTaskCompleted(success: !Task.isCancelled)
			}
			task.expirationHandler = { work.cancel() }
		}
	}

	static func schedule() {
		guard RefreshStore.isEnabled else {
			BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
			return
		}
		let request = BGProcessingTaskRequest(identifier: taskID)
		request.requiresNetworkConnectivity = true
		request.earliestBeginDate = Date(timeIntervalSinceNow: 4 * 60 * 60)
		do { try BGTaskScheduler.shared.submit(request) }
		catch { DevLog.shared.error(error, while: "Scheduling auto-refresh", category: "Refresh") }
	}
}
