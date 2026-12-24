import XCTest
@testable import QuillCore

final class DeviceShareTests: XCTestCase {
	func testCoverage() {
		XCTAssertEqual(DeviceShare.coverage(hasProfile: false, provisionsAllDevices: nil, devices: nil), .unknown)
		XCTAssertEqual(DeviceShare.coverage(hasProfile: true, provisionsAllDevices: true, devices: nil), .anyDevice)
		XCTAssertEqual(DeviceShare.coverage(hasProfile: true, provisionsAllDevices: nil, devices: ["a", "b"]), .listed(2))
		XCTAssertEqual(DeviceShare.coverage(hasProfile: true, provisionsAllDevices: false, devices: []), .noDevices)
	}

	func testPageEscapesTheAppNameAndKeepsTheLink() {
		let page = DeviceShare.page(appName: "<b>Tom & \"Jerry\"</b>", installLink: "itms-services://?action=download-manifest&url=x")
		XCTAssertFalse(page.contains("<b>"))
		XCTAssertTrue(page.contains("&lt;b&gt;Tom &amp; &quot;Jerry&quot;&lt;/b&gt;"))
		XCTAssertTrue(page.contains("href=\"itms-services://?action=download-manifest&amp;url=x\""))
	}
}
