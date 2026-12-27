import XCTest
@testable import QuillCore

final class PairingRulesTests: XCTestCase {
	func testReadsTheAnnouncementFromAPlist() throws {
		let plist = try PropertyListSerialization.data(
			fromPropertyList: ["name": "Quill", "authTag": Data([1, 2])] as [String: Any], format: .xml, options: 0)
		XCTAssertEqual(PairingRules.txtRecord(from: plist), ["name": Data("Quill".utf8), "authTag": Data([1, 2])])
	}

	func testRejectsAnythingThatIsNotAnAnnouncement() throws {
		XCTAssertNil(PairingRules.txtRecord(from: Data("nope".utf8)))
		XCTAssertNil(PairingRules.txtRecord(from: try PropertyListSerialization.data(fromPropertyList: [String: Any](), format: .xml, options: 0)))
	}

	func testOnlyThisDeviceMayAnswer() {
		let own = ["192.168.1.127", "fe80::1c2:3%en0"]
		XCTAssertTrue(PairingRules.isOwnAddress("::ffff:192.168.1.127", own: own))
		XCTAssertTrue(PairingRules.isOwnAddress("fe80::1c2:3%en0", own: own))
		XCTAssertTrue(PairingRules.isOwnAddress("::1", own: []))
		XCTAssertFalse(PairingRules.isOwnAddress("::ffff:192.168.1.50", own: own))
		XCTAssertFalse(PairingRules.isOwnAddress("fe80::9", own: own))
	}

	func testSpacesTheCode() {
		XCTAssertEqual(PairingRules.spaced("012345"), "012 345")
		XCTAssertEqual(PairingRules.spaced("1234"), "1234")
	}
}
