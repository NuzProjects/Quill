import XCTest
@testable import QuillCore

final class SetupRulesTests: XCTestCase {
	/// Server installs only need a certificate. Pairing and the VPN are extras.
	func testServerNeedsOnlyACertificate() {
		var state = SetupRules.State()
		XCTAssertEqual(SetupRules.remaining(in: SetupRules.steps(for: state)), 1)
		state.certificate = .good
		let steps = SetupRules.steps(for: state)
		XCTAssertEqual(SetupRules.remaining(in: steps), 0)
		XCTAssertEqual(steps.map(\.kind), [.certificate, .pairing, .vpn, .notifications])
	}

	func testIdeviceAlsoNeedsPairingAndVPN() {
		var state = SetupRules.State(certificate: .good, usesIdevice: true)
		XCTAssertEqual(SetupRules.remaining(in: SetupRules.steps(for: state)), 2)
		state.isPaired = true
		state.isVPNConnected = true
		XCTAssertEqual(SetupRules.remaining(in: SetupRules.steps(for: state)), 0)
	}

	func testOnlyAWorkingCertificateCounts() {
		for (health, isDone) in [(CertificateHealth.good, true), (.expiringSoon, true), (.expired, false), (.revoked, false)] {
			let steps = SetupRules.steps(for: SetupRules.State(certificate: health))
			XCTAssertEqual(steps.first?.isDone, isDone)
		}
	}

	func testHidesDeviceStepsWhenNothingCanUseThem() {
		let steps = SetupRules.steps(for: SetupRules.State(supportsDeviceTools: false))
		XCTAssertEqual(steps.map(\.kind), [.certificate, .notifications])
	}
}
