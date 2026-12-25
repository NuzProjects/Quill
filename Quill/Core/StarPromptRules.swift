import Foundation

/// When Quill may ask for a GitHub star: once a day for one week.
enum StarPromptRules {
	static let days = 7

	static func isDue(on now: Date, started: Date, lastShown: Date?, starred: Bool, calendar: Calendar = .current) -> Bool {
		guard !starred else { return false }
		let day = calendar.dateComponents([.day], from: calendar.startOfDay(for: started), to: calendar.startOfDay(for: now)).day ?? days
		guard (0..<days).contains(day) else { return false }
		guard let lastShown else { return true }
		return !calendar.isDate(lastShown, inSameDayAs: now)
	}
}
