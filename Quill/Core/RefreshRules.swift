import Foundation

/// The dates that decide when an installed app is re-signed and reinstalled on its own.
enum RefreshRules {
	static let defaultLeadDays = 3
	/// How long to leave an app alone after refreshing it failed.
	static let retryDelay: TimeInterval = 6 * 60 * 60

	/// True once the app has less than `leadDays` left, including after it expired.
	static func isDue(_ expiry: Date, leadDays: Int, now: Date = Date()) -> Bool {
		expiry.timeIntervalSince(now) < Double(leadDays) * 86400
	}

	/// Re-signing is only worth it when it buys more than another day.
	static func extends(_ new: Date, beyond current: Date) -> Bool {
		new.timeIntervalSince(current) > 86400
	}

	/// A day before the app stops opening, or nil when that has already passed.
	static func reminderDate(for expiry: Date, now: Date = Date()) -> Date? {
		let date = expiry.addingTimeInterval(-86400)
		return date > now ? date : nil
	}

	static func canRetry(lastFailure: Date?, now: Date = Date()) -> Bool {
		guard let lastFailure else { return true }
		return now.timeIntervalSince(lastFailure) >= retryDelay
	}
}
