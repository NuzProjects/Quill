import AltSourceKit
import Foundation
import UserNotifications

/// Tells the user when their sources publish new apps or new versions, installed or not.
@MainActor
enum SourceNews {
	static let enabledKey = "Quill.sourceNews"
	/// What each source listed the last time it was read, by source address.
	private static let seenKey = "Quill.sourceNews.seen"

	static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

	/// Asks for notification permission and notes what the sources list now. False if it's refused.
	static func enable() async -> Bool {
		let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
		if granted { Task { await SourceUpdateChecker.check(force: true) } }
		return granted
	}

	static func forget() {
		UserDefaults.standard.removeObject(forKey: seenKey)
	}

	static func report(_ repositories: [(AltSource, ASRepository)], sources: [AltSource], skipping: Set<String>) async {
		guard isEnabled, !repositories.isEmpty else { return }
		let center = UNUserNotificationCenter.current()
		let status = await center.notificationSettings().authorizationStatus
		guard status == .authorized || status == .provisional else {
			DevLog.shared.log(.warning, "Skipped source news notification (permission: \(status.rawValue)).", category: "Notifications")
			return
		}

		var seen = UserDefaults.standard.dictionary(forKey: seenKey) as? [String: [String]] ?? [:]
		// A removed source is forgotten; one that failed to load keeps what it had.
		let added = Set(sources.compactMap { $0.sourceURL?.absoluteString })
		seen = seen.filter { added.contains($0.key) }

		var names: [String] = []
		var changed: [String] = []
		for (source, repository) in repositories {
			guard let address = source.sourceURL?.absoluteString else { continue }
			let listed = repository.apps.map { app in
				(name: app.currentName, key: "\(app.id ?? app.currentName)|\(app.currentVersion ?? app.downloadURL?.absoluteString ?? "")")
			}
			let old = Set(seen[address] ?? [])
			// Kept together with the old entries, so a source that drops a version and
			// brings it back isn't announced twice.
			seen[address] = Array(old.union(listed.map(\.key)))
			// The first read of a source only records it.
			guard !old.isEmpty else { continue }
			let fresh = listed.filter { !old.contains($0.key) && !skipping.contains($0.name) }
			guard !fresh.isEmpty else { continue }
			changed.append(source.name ?? "A source")
			for item in fresh where !names.contains(item.name) { names.append(item.name) }
		}
		guard !names.isEmpty else {
			UserDefaults.standard.set(seen, forKey: seenKey)
			return
		}

		let content = UNMutableNotificationContent()
		content.title = changed.count == 1 ? "\(changed[0]) has updates" : "\(changed.count) sources have updates"
		content.body = names.prefix(3).joined(separator: ", ") + (names.count > 3 ? " and \(names.count - 3) more" : "")
		content.sound = .default
		content.userInfo = ["sourceNews": true]
		do {
			try await center.add(UNNotificationRequest(identifier: "source-news-\(UUID().uuidString)", content: content, trigger: nil))
			UserDefaults.standard.set(seen, forKey: seenKey)
			DevLog.shared.log(.info, "Sent source news notification for \(names.count) item(s).", category: "Notifications")
		} catch {
			DevLog.shared.error(error, while: "Scheduling source news notification", category: "Notifications")
		}
	}
}
