import CoreData
import Foundation
import UserNotifications

/// One notification each Sunday: what's expiring, what has updates and how the certificates are doing.
///
/// Local notifications carry fixed text, so the coming weeks are rewritten whenever Quill runs.
@MainActor
enum WeeklySummary {
	static let enabledKey = "Quill.weeklySummary"
	private static let sourceUpdatesKey = "Quill.weeklySummary.sourceUpdates"
	private static let gitHubUpdatesKey = "Quill.weeklySummary.gitHubUpdates"
	private static let identifiers = (0..<4).map { "weekly-summary-\($0)" }

	/// Remembered by Library app, because the update checks don't run on every launch.
	static func recordSourceUpdates(_ updates: [String: String]) {
		UserDefaults.standard.set(updates, forKey: sourceUpdatesKey)
	}

	static func recordGitHubUpdates(_ updates: [String: String]) {
		UserDefaults.standard.set(updates, forKey: gitHubUpdatesKey)
	}

	static func markHandled(_ uuid: String) {
		for key in [sourceUpdatesKey, gitHubUpdatesKey] {
			var updates = UserDefaults.standard.dictionary(forKey: key) ?? [:]
			updates[uuid] = nil
			UserDefaults.standard.set(updates, forKey: key)
		}
	}

	/// Asks for notification permission when the summary is switched on. False if it's refused.
	static func enable() async -> Bool {
		let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
		if granted { schedule() }
		return granted
	}

	static func schedule() {
		let center = UNUserNotificationCenter.current()
		guard UserDefaults.standard.bool(forKey: enabledKey) else {
			center.removePendingNotificationRequests(withIdentifiers: identifiers)
			return
		}

		let signed = Signed.fetchRequest()
		signed.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false)]
		let copies = (try? Storage.shared.context.fetch(signed)) ?? []
		let apps = _apps(copies)
		let certificates = Storage.shared.getAllCertificates().map {
			WeeklySummaryRules.Certificate(name: $0.nickname ?? "Certificate", snapshot: $0.snapshot)
		}
		let updates = _updates(copies)

		let dates = WeeklySummaryRules.dates(after: Date(), count: identifiers.count)
		for (index, (identifier, date)) in zip(identifiers, dates).enumerated() {
			let content = UNMutableNotificationContent()
			content.title = "Your week in Quill"
			// Only the next one can say anything about updates.
			content.body = WeeklySummaryRules.body(on: date, apps: apps, certificates: certificates, updates: index == 0 ? updates : nil)
			content.sound = .default
			content.userInfo = ["weeklySummary": true]
			let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
			center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
		}
	}

	/// The newest signed copy of each app, plus the running copy of Quill.
	private static func _apps(_ copies: [Signed]) -> [WeeklySummaryRules.App] {
		let quill = Bundle.main.bundleIdentifier ?? ""
		var seen: Set<String> = [quill]
		var apps = copies.compactMap { app -> WeeklySummaryRules.App? in
			guard let identifier = app.identifier, seen.insert(identifier).inserted else { return nil }
			let profile = Storage.shared.getAppDirectory(for: app).flatMap { _profileExpiry(in: $0) }
			guard let expiry = profile ?? app.certificate?.expiration else { return nil }
			return .init(name: app.name ?? "An app", expiry: expiry)
		}
		if let expiry = _profileExpiry(in: Bundle.main.bundleURL) {
			apps.append(.init(name: "Quill", expiry: expiry))
		}
		return apps
	}

	private static func _profileExpiry(in directory: URL) -> Date? {
		guard let profile = try? Data(contentsOf: directory.appendingPathComponent("embedded.mobileprovision")) else { return nil }
		return profileExpiration(of: profile)
	}

	/// Names of apps still in the Library that had an update at the last check.
	private static func _updates(_ copies: [Signed]) -> [String] {
		let imported = (try? Storage.shared.context.fetch(Imported.fetchRequest())) ?? []
		let live = Set(copies.compactMap(\.uuid) + imported.compactMap(\.uuid))
		return [sourceUpdatesKey, gitHubUpdatesKey].flatMap { key -> [String] in
			let updates = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
			return updates.filter { live.contains($0.key) }.map(\.value)
		}
	}
}
