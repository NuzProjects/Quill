import XCTest
@testable import QuillCore

final class SellerFilesTests: XCTestCase {
	func testKindFromName() {
		XCTAssertEqual(SellerFiles.kind(name: "Cert.P12", data: Data()), .key)
		XCTAssertEqual(SellerFiles.kind(name: "a.mobileprovision", data: Data()), .profile)
		XCTAssertEqual(SellerFiles.kind(name: "order.zip", data: Data()), .zip)
		XCTAssertEqual(SellerFiles.kind(name: "password", data: Data()), .note)
	}

	func testKindFromContents() {
		XCTAssertEqual(SellerFiles.kind(name: "Unknown", data: Data([0x50, 0x4B, 0x03, 0x04, 0])), .zip)
		XCTAssertEqual(SellerFiles.kind(name: "Unknown", data: Data([0x30, 0x82, 0x0C, 0x00, 0x02, 0x01, 0x03, 0x30])), .key)
		XCTAssertEqual(SellerFiles.kind(name: "Unknown", data: Data("xx<plist><key>TeamIdentifier</key>".utf8)), .profile)
		XCTAssertEqual(SellerFiles.kind(name: "profile.mobileconfig", data: Data("<plist></plist>".utf8)), .other)
	}

	func testPasswords() {
		XCTAssertEqual(SellerFiles.passwords(in: "abc123\n"), ["abc123"])
		XCTAssertEqual(SellerFiles.passwords(in: "Thanks!\nP12 Password: se:cret\n"), ["se:cret"])
		XCTAssertEqual(SellerFiles.passwords(in: "Thanks\nfor your order"), [])
	}

	func testPairPrefersSameFolder() {
		let pair = SellerFiles.pair(
			keys: [URL(fileURLWithPath: "/a/one.p12"), URL(fileURLWithPath: "/b/two.p12")],
			profiles: [URL(fileURLWithPath: "/b/two.mobileprovision")]
		)
		XCTAssertEqual(pair.key?.lastPathComponent, "two.p12")
		XCTAssertEqual(pair.profile?.lastPathComponent, "two.mobileprovision")
	}

	func testAddress() {
		XCTAssertEqual(SellerFiles.address(" example.com/orders ")?.absoluteString, "https://example.com/orders")
		XCTAssertEqual(SellerFiles.address("http://example.com")?.absoluteString, "https://example.com")
		XCTAssertNil(SellerFiles.address("my order"))
		XCTAssertNil(SellerFiles.address(""))
	}
}
