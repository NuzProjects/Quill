import XCTest
@testable import QuillCore

final class RefreshRulesTests: XCTestCase {
	private let now = Date(timeIntervalSince1970: 1_800_000_000)
	private func days(_ count: Double) -> Date { now.addingTimeInterval(count * 86400) }

	func testDueInsideTheLeadTimeAndAfterExpiry() {
		XCTAssertFalse(RefreshRules.isDue(days(4), leadDays: 3, now: now))
		XCTAssertTrue(RefreshRules.isDue(days(2), leadDays: 3, now: now))
		XCTAssertTrue(RefreshRules.isDue(days(-5), leadDays: 3, now: now))
	}

	func testOnlyWorthResigningForMoreThanADay() {
		XCTAssertTrue(RefreshRules.extends(days(7), beyond: days(2)))
		XCTAssertFalse(RefreshRules.extends(days(2), beyond: days(2)))
		XCTAssertFalse(RefreshRules.extends(days(2.5), beyond: days(2)))
	}

	func testRemindsADayAhead() {
		XCTAssertEqual(RefreshRules.reminderDate(for: days(5), now: now), days(4))
		XCTAssertNil(RefreshRules.reminderDate(for: days(0.5), now: now))
	}

	func testWarnsShortlyBeforeAndForAWhileAfter() {
		XCTAssertFalse(RefreshRules.shouldWarn(days(4), now: now))
		XCTAssertTrue(RefreshRules.shouldWarn(days(2), now: now))
		XCTAssertTrue(RefreshRules.shouldWarn(days(-13), now: now))
		XCTAssertFalse(RefreshRules.shouldWarn(days(-15), now: now))
	}

	func testWaitsBeforeRetrying() {
		XCTAssertTrue(RefreshRules.canRetry(lastFailure: nil, now: now))
		XCTAssertFalse(RefreshRules.canRetry(lastFailure: days(-0.1), now: now))
		XCTAssertTrue(RefreshRules.canRetry(lastFailure: days(-1), now: now))
	}
}
