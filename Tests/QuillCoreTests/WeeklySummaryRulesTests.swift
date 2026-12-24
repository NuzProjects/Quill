import XCTest
@testable import QuillCore

final class WeeklySummaryRulesTests: XCTestCase {
	private let now = Date(timeIntervalSince1970: 1_800_000_000)
	private func days(_ count: Double) -> Date { now.addingTimeInterval(count * 86400) }

	func testDatesAreSundaysAtTenAWeekApart() {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: "UTC")!
		let dates = WeeklySummaryRules.dates(after: now, count: 4, calendar: calendar)
		XCTAssertEqual(dates.count, 4)
		for date in dates {
			XCTAssertEqual(calendar.component(.weekday, from: date), 1)
			XCTAssertEqual(calendar.component(.hour, from: date), 10)
		}
		XCTAssertEqual(dates[1].timeIntervalSince(dates[0]), 7 * 86400)
		XCTAssertGreaterThan(dates[0], now)
	}

	func testBodyListsExpiringAppsUpdatesAndCertificates() {
		let body = WeeklySummaryRules.body(
			on: now,
			apps: [.init(name: "Later", expiry: days(30)), .init(name: "Soon", expiry: days(2)), .init(name: "Gone", expiry: days(-1))],
			certificates: [
				.init(name: "Main", snapshot: .init(id: "1", expiration: days(200), revoked: false, isAppleID: false)),
				.init(name: "Old", snapshot: .init(id: "2", expiration: days(200), revoked: true, isAppleID: false))
			],
			updates: ["B", "A", "A"]
		)
		XCTAssertEqual(body, "Apps: Gone has expired, Soon expires in 2 days.\nUpdates: A, B.\nCertificates: 1 working, 1 revoked.")
	}

	func testUnknownUpdatesAreLeftOutAndLongListsShortened() {
		let apps = (1...5).map { WeeklySummaryRules.App(name: "App\($0)", expiry: days(Double($0))) }
		let body = WeeklySummaryRules.body(on: now, apps: apps, certificates: [], updates: nil)
		XCTAssertEqual(body, "Apps: App1 expires in 1 day, App2 expires in 2 days, App3 expires in 3 days and 2 more.\nNo certificates added.")
	}
}
