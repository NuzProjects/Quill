import XCTest
@testable import QuillCore

final class KeychainGroupsTests: XCTestCase {
	func testWildcardProfileGetsOwnGroup() {
		let result = KeychainGroups.unique(in: ["get-task-allow": true], allowed: ["TEAM123456.*"], team: "TEAM123456", bundleID: "com.example.app")
		XCTAssertEqual(result?[KeychainGroups.key] as? [String], ["TEAM123456.com.example.app"])
		XCTAssertEqual(result?["get-task-allow"] as? Bool, true)
	}

	func testProfileThatDoesNotAllowItIsLeftAlone() {
		XCTAssertNil(KeychainGroups.unique(in: [:], allowed: ["TEAM123456.com.other"], team: "TEAM123456", bundleID: "com.example.app"))
		XCTAssertNil(KeychainGroups.unique(in: [:], allowed: [], team: "TEAM123456", bundleID: "com.example.app"))
	}

	func testExactGroupIsAllowed() {
		XCTAssertNotNil(KeychainGroups.unique(in: [:], allowed: ["TEAM123456.com.example.app"], team: "TEAM123456", bundleID: "com.example.app"))
	}
}
