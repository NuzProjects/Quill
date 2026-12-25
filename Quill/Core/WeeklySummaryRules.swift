import Foundation

/// The wording and timing of the weekly summary notification.
enum WeeklySummaryRules {
	struct Certificate {
		let name: String
		let snapshot: CertificateSnapshot
	}

	struct App {
		let name: String
		let expiry: Date
	}

	/// The next `count` Sundays at 10 in the morning.
	static func dates(after now: Date, count: Int, calendar: Calendar = .current) -> [Date] {
		var dates: [Date] = []
		var last = now
		while dates.count < count, let next = calendar.nextDate(after: last, matching: DateComponents(hour: 10, minute: 0, weekday: 1), matchingPolicy: .nextTime) {
			dates.append(next)
			last = next
		}
		return dates
	}

	/// The text for the summary delivered on `date`. Pass nil for `updates` when they can't be known that far ahead.
	static func body(on date: Date, apps: [App], certificates: [Certificate], updates: [String]?) -> String {
		var lines = [_apps(apps, on: date)]
		if let updates {
			let names = Set(updates).sorted()
			lines.append(names.isEmpty ? "No app updates found." : "Updates: \(_list(names)).")
		}
		lines.append(_certificates(certificates, on: date))
		return lines.joined(separator: "\n")
	}

	/// Apps that stop opening in the coming week, or did in the past one.
	private static func _apps(_ apps: [App], on date: Date) -> String {
		let week = 7.0 * 86400
		let near = apps
			.filter { abs($0.expiry.timeIntervalSince(date)) <= week }
			.sorted { $0.expiry < $1.expiry }
		guard !near.isEmpty else { return "No apps expire this week." }
		return "Apps: " + _list(near.map { "\($0.name) \(_when($0.expiry, from: date))" }) + "."
	}

	private static func _certificates(_ certificates: [Certificate], on date: Date) -> String {
		guard !certificates.isEmpty else { return "No certificates added." }
		var working = 0, expired = 0, revoked = 0
		var soon: [String] = []
		for certificate in certificates {
			switch CertificateRules.health(of: certificate.snapshot, now: date) {
			case .good: working += 1
			case .expired: expired += 1
			case .revoked: revoked += 1
			case .expiringSoon:
				soon.append("\(certificate.name) \(_when(certificate.snapshot.expiration ?? date, from: date))")
			}
		}
		var parts: [String] = []
		if working > 0 { parts.append("\(working) working") }
		if !soon.isEmpty { parts.append(_list(soon)) }
		if expired > 0 { parts.append("\(expired) expired") }
		if revoked > 0 { parts.append("\(revoked) revoked") }
		return "Certificates: " + parts.joined(separator: ", ") + "."
	}

	private static func _when(_ expiry: Date, from date: Date) -> String {
		guard expiry > date else { return "has expired" }
		let days = Int((expiry.timeIntervalSince(date) / 86400).rounded(.up))
		return days == 1 ? "expires in 1 day" : "expires in \(days) days"
	}

	/// The first three, then how many more.
	private static func _list(_ items: [String]) -> String {
		let shown = items.prefix(3).joined(separator: ", ")
		return items.count > 3 ? "\(shown) and \(items.count - 3) more" : shown
	}
}
