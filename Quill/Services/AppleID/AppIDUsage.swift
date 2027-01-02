import Foundation

/// Free Apple IDs can register 10 new App IDs per rolling 7 days. Quill can't ask Apple
/// how many are left, so it counts the ones it registered itself.
enum AppIDUsage {
	static let weeklyLimit = 10
	private static func _key(_ teamID: String) -> String { "Quill.appIDUsage.\(teamID)" }

	static func record(_ identifier: String, teamID: String, created: Bool) {
		var log = _log(teamID)
		if created { log[identifier] = Date().timeIntervalSince1970 }
		else if log[identifier] == nil { log[identifier] = 0 }
		UserDefaults.standard.set(log, forKey: _key(teamID))
	}

	/// Whether this identifier is already registered, so signing it again costs nothing.
	static func isKnown(_ identifier: String, teamID: String) -> Bool { _log(teamID)[identifier] != nil }

	/// App IDs created in the last 7 days, oldest first.
	static func recent(teamID: String) -> [Date] {
		let cutoff = Date().addingTimeInterval(-7 * 86400).timeIntervalSince1970
		return _log(teamID).values.filter { $0 > cutoff }.sorted().map { Date(timeIntervalSince1970: $0) }
	}

	/// When the oldest App ID from the last 7 days stops counting against the limit.
	static func nextSlot(teamID: String) -> Date? { recent(teamID: teamID).first?.addingTimeInterval(7 * 86400) }

	private static func _log(_ teamID: String) -> [String: Double] {
		UserDefaults.standard.dictionary(forKey: _key(teamID)) as? [String: Double] ?? [:]
	}
}
