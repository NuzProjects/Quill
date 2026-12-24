import XCTest
@testable import QuillCore

final class ProgressThrottleTests: XCTestCase {
	func testReportsOnlyVisibleSteps() {
		var throttle = ProgressThrottle()
		let reported = (0...10_000).filter { throttle.shouldReport(Double($0) / 10_000) }
		XCTAssertLessThanOrEqual(reported.count, 102)
		XCTAssertEqual(reported.first, 0)
		XCTAssertEqual(reported.last, 10_000)
	}

	func testReportsRestartAndCompletion() {
		var throttle = ProgressThrottle()
		XCTAssertTrue(throttle.shouldReport(0.5))
		XCTAssertFalse(throttle.shouldReport(0.505))
		XCTAssertTrue(throttle.shouldReport(0.1))
		XCTAssertTrue(throttle.shouldReport(1))
	}
}
