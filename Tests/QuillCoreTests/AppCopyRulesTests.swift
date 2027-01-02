import XCTest
@testable import QuillCore

final class AppCopyRulesTests: XCTestCase {
	func testFirstCopy() {
		let copy = AppCopyRules.next(identifier: "com.example.app", name: "App", taken: ["com.example.app"])
		XCTAssertEqual(copy.identifier, "com.example.app.2")
		XCTAssertEqual(copy.name, "App 2")
	}

	func testSkipsTakenNumbers() {
		let copy = AppCopyRules.next(identifier: "com.example.app", name: "App", taken: ["com.example.app.2", "com.Example.App.3"])
		XCTAssertEqual(copy.identifier, "com.example.app.4")
	}

	func testCopyOfACopyCountsOn() {
		let copy = AppCopyRules.next(identifier: "com.example.app.2", name: "App 2", taken: ["com.example.app.2"])
		XCTAssertEqual(copy.identifier, "com.example.app.3")
		XCTAssertEqual(copy.name, "App 3")
	}

	func testAppWhoseOwnIdentifierEndsInANumber() {
		let copy = AppCopyRules.next(identifier: "com.example.game.2", name: "Game", taken: [])
		XCTAssertEqual(copy.identifier, "com.example.game.2.2")
	}
}
