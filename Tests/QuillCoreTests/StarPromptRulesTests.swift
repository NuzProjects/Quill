import XCTest
@testable import QuillCore

final class StarPromptRulesTests: XCTestCase {
	private var calendar: Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: "UTC")!
		return calendar
	}
	private let start = Date(timeIntervalSince1970: 1_800_000_000)
	private func days(_ count: Double) -> Date { start.addingTimeInterval(count * 86400) }

	private func isDue(_ now: Date, lastShown: Date? = nil, starred: Bool = false) -> Bool {
		StarPromptRules.isDue(on: now, started: start, lastShown: lastShown, starred: starred, calendar: calendar)
	}

	func testAsksOncePerDay() {
		XCTAssertTrue(isDue(start))
		XCTAssertFalse(isDue(start, lastShown: start))
		XCTAssertTrue(isDue(days(1), lastShown: start))
	}

	func testStopsAfterAWeek() {
		XCTAssertTrue(isDue(days(6)))
		XCTAssertFalse(isDue(days(7)))
		XCTAssertFalse(isDue(days(-1)))
	}

	func testStopsOnceStarred() {
		XCTAssertFalse(isDue(days(1), starred: true))
	}
}
