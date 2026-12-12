import XCTest
@testable import QuillCore

final class PayloadRangeTests: XCTestCase {
	func testWholeFileWhenThereIsNoUsableRange() {
		XCTAssertEqual(PayloadRange.bytes(header: nil, size: 1000), 1000)
		XCTAssertEqual(PayloadRange.bytes(header: "items=0-5", size: 1000), 1000)
		XCTAssertEqual(PayloadRange.bytes(header: "bytes=0-1,5-9", size: 1000), 1000)
	}

	func testRanges() {
		XCTAssertEqual(PayloadRange.bytes(header: "bytes=0-", size: 1000), 1000)
		XCTAssertEqual(PayloadRange.bytes(header: "bytes=0-499", size: 1000), 500)
		XCTAssertEqual(PayloadRange.bytes(header: "bytes=900-5000", size: 1000), 100)
		XCTAssertEqual(PayloadRange.bytes(header: "bytes=-200", size: 1000), 200)
		XCTAssertEqual(PayloadRange.bytes(header: "bytes=2000-", size: 1000), 0)
		XCTAssertEqual(PayloadRange.bytes(header: "bytes=9-3", size: 1000), 0)
	}
}
