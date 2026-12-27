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

	func testWiFiNeedsARealAddress() {
		XCTAssertTrue(PairingRules.isOnWiFi([("lo0", "127.0.0.1"), ("pdp_ip0", "10.20.1.4"), ("en0", "192.168.1.127")]))
		XCTAssertFalse(PairingRules.isOnWiFi([("en0", "fe80::1%en0"), ("en0", "169.254.3.4")]))
		XCTAssertFalse(PairingRules.isOnWiFi([]))
	}

	func testCellularVPNAndHotspotAreNotWiFi() {
		XCTAssertFalse(PairingRules.isOnWiFi([("lo0", "127.0.0.1"), ("pdp_ip0", "10.20.1.4"), ("utun3", "10.7.0.1")]))
		XCTAssertFalse(PairingRules.isOnWiFi([("pdp_ip0", "10.20.1.4"), ("bridge100", "172.20.10.1"), ("en2", "192.168.2.1")]))
	}

	func testSpacesTheCode() {
		XCTAssertEqual(PairingRules.spaced("012345"), "012 345")
		XCTAssertEqual(PairingRules.spaced("1234"), "1234")
	}

	func testTellsARefusedPairingFromAnUnreachableDevice() {
		XCTAssertTrue(PairingRules.isRefusal("Pair verify failed (103)"))
		XCTAssertTrue(PairingRules.isRefusal("Pairing rejected: Pairing is not allowed (103)"))
		XCTAssertTrue(PairingRules.isRefusal("RemotePairing(SrpAuthFailed) (103)"))
		XCTAssertFalse(PairingRules.isRefusal("device socket io failed: Connection refused (os error 61) (1)"))
		XCTAssertFalse(PairingRules.isRefusal("No tunnel"))
	}

	func testARefusalIsOnlyAboutTheFileItWasFor() {
		let old = Date(timeIntervalSince1970: 1_000)
		XCTAssertTrue(PairingRules.isRefused(file: old, refused: old))
		XCTAssertFalse(PairingRules.isRefused(file: old.addingTimeInterval(60), refused: old))
		XCTAssertFalse(PairingRules.isRefused(file: old, refused: nil))
		XCTAssertFalse(PairingRules.isRefused(file: nil, refused: old))
	}
}
