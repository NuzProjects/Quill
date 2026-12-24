import XCTest
@testable import QuillCore

final class AppDataRulesTests: XCTestCase {
	func testAccessDependsOnHowTheAppWasSigned() {
		XCTAssertEqual(AppDataRules.access(for: ["Entitlements": ["get-task-allow": true]]), .full)
		XCTAssertEqual(AppDataRules.access(for: ["UIFileSharingEnabled": true, "Entitlements": ["get-task-allow": false]]), .documents)
		XCTAssertNil(AppDataRules.access(for: ["Entitlements": [String: Any]()]))
	}

	func testIncludesOnlyBackedUpFolders() {
		XCTAssertTrue(AppDataRules.includes("Documents/save.dat", access: .full))
		XCTAssertTrue(AppDataRules.includes("Library/Preferences/com.example.plist", access: .full))
		XCTAssertFalse(AppDataRules.includes("Library/Caches/big", access: .full))
		XCTAssertTrue(AppDataRules.includes("Library/CachesKeep/file", access: .full))
		XCTAssertFalse(AppDataRules.includes("tmp/file", access: .full))
		XCTAssertFalse(AppDataRules.includes("Library/Preferences/com.example.plist", access: .documents))
	}

	func testRejectsPathsThatEscape() {
		for path in ["Documents/../Library/x", "/Documents/x", "Documents//x", "Documents/./x", "..", ""] {
			XCTAssertFalse(AppDataRules.includes(path, access: .full), path)
		}
	}

	func testParentsAndFileName() {
		XCTAssertEqual(AppDataRules.parents(of: "Documents/a/b"), ["Documents", "Documents/a"])
		XCTAssertEqual(AppDataRules.parents(of: "Documents"), [])
		let date = Date(timeIntervalSince1970: 0)
		XCTAssertEqual(
			AppDataRules.fileName(appName: "My/Game: 2", date: date, timeZone: TimeZone(identifier: "UTC")!),
			"My-Game- 2 1970-01-01 00.00.00"
		)
	}
}
