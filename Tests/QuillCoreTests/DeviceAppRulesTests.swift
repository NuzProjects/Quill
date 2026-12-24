import XCTest
@testable import QuillCore

final class DeviceAppRulesTests: XCTestCase {
	private let now = Date(timeIntervalSince1970: 1_800_000_000)

	private func app(
		_ bundleID: String = "com.example.app",
		applicationID: String? = "TEAM.com.example.app",
		signer: String? = "Apple Development: someone",
		type: String? = "User"
	) -> DeviceAppRules.App {
		.init(bundleID: bundleID, name: "App", version: "1.0", applicationID: applicationID,
			  signer: signer, type: type, profileValidated: false)
	}

	private func profile(_ applicationID: String, days: Double = 7) -> DeviceAppRules.Profile {
		.init(uuid: applicationID + String(days), name: "p", applicationID: applicationID,
			  expiration: now.addingTimeInterval(days * 86_400))
	}

	func testStoreAndSystemAppsAreNotSideloaded() {
		XCTAssertTrue(DeviceAppRules.isSideloaded(app(), profiles: []))
		XCTAssertFalse(DeviceAppRules.isSideloaded(app(signer: "Apple iPhone OS Application Signing"), profiles: []))
		XCTAssertFalse(DeviceAppRules.isSideloaded(app(signer: "TestFlight Beta Distribution"), profiles: []))
		XCTAssertFalse(DeviceAppRules.isSideloaded(app(type: "System"), profiles: []))
		XCTAssertFalse(DeviceAppRules.isSideloaded(app(signer: nil), profiles: []))
	}

	func testExpirationPrefersTheAppsOwnProfile() {
		let profiles = [profile("TEAM.com.example.app", days: 3), profile("TEAM.com.example.app", days: 7), profile("TEAM.*", days: 300)]
		XCTAssertEqual(DeviceAppRules.expiration(of: app(), in: profiles), profiles[1].expiration)
		XCTAssertEqual(DeviceAppRules.expiration(of: app(), in: [profiles[2]]), profiles[2].expiration)
		XCTAssertNil(DeviceAppRules.expiration(of: app(), in: [profile("OTHER.*")]))
	}

	func testUnusedProfiles() {
		let kept = [
			profile("TEAM.com.example.app"),
			profile("TEAM.com.example.app.widget"),
			profile("TEAM.com.example.app.*"),
			profile("TEAM.*"),
		]
		let unused = [
			profile("TEAM.com.example.gone"),
			profile("TEAM.com.example.apple"),
			profile("OTHER.com.example.app"),
			profile("TEAM.com.example.app", days: -1),
		]
		XCTAssertEqual(DeviceAppRules.unusedProfiles(kept + unused, apps: [app()], now: now), unused)
		XCTAssertEqual(DeviceAppRules.unusedProfiles(unused, apps: [], now: now), [])
	}

	func testAppWithoutEntitlementsKeepsProfilesByBundleID() {
		let profiles = [profile("TEAM.com.example.app")]
		XCTAssertEqual(DeviceAppRules.unusedProfiles(profiles, apps: [app(applicationID: nil)], now: now), [])
	}

	func testReadsAProfileInsideItsSignature() {
		let xml = """
		<?xml version="1.0" encoding="UTF-8"?>
		<plist version="1.0"><dict>
		<key>UUID</key><string>ABC</string>
		<key>Name</key><string>Mine</string>
		<key>ExpirationDate</key><date>2027-01-01T00:00:00Z</date>
		<key>Entitlements</key><dict><key>application-identifier</key><string>TEAM.*</string></dict>
		</dict></plist>
		"""
		let data = Data([0x30, 0x82, 0x00]) + Data(xml.utf8) + Data([0x00, 0xA0])
		let parsed = DeviceAppRules.profile(from: data)
		XCTAssertEqual(parsed?.uuid, "ABC")
		XCTAssertEqual(parsed?.applicationID, "TEAM.*")
		XCTAssertNil(DeviceAppRules.profile(from: Data("junk".utf8)))
	}
}
