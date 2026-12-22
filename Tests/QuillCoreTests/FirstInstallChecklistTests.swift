import XCTest
@testable import QuillCore

final class FirstInstallChecklistTests: XCTestCase {
	func testShowsOnlyOnce() throws {
		let name = "FirstInstallChecklistTests"
		let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
		defaults.removePersistentDomain(forName: name)
		defer { defaults.removePersistentDomain(forName: name) }
		XCTAssertTrue(FirstInstallChecklist.claim(in: defaults))
		XCTAssertFalse(FirstInstallChecklist.claim(in: defaults))
	}

	func testCoversVPNCertificateAndDeveloperMode() {
		for usesDeviceVPN in [true, false] {
			let message = FirstInstallChecklist.message(usesDeviceVPN: usesDeviceVPN)
			XCTAssertTrue(message.contains("VPN"))
			XCTAssertTrue(message.contains("Certificate"))
			XCTAssertTrue(message.contains("Developer Mode"))
		}
	}

	/// Only the idevice method needs LocalDevVPN. For Server installs another VPN gets in the way.
	func testVPNAdviceMatchesInstallMethod() {
		XCTAssertTrue(FirstInstallChecklist.message(usesDeviceVPN: true).contains("LocalDevVPN"))
		XCTAssertFalse(FirstInstallChecklist.message(usesDeviceVPN: false).contains("LocalDevVPN"))
	}
}
