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
		state.isVPNOn = true
		XCTAssertEqual(SetupRules.remaining(in: SetupRules.steps(for: state)), 0)
	}

	func testOnlyAWorkingCertificateCounts() {
		for (health, isDone) in [(CertificateHealth.good, true), (.expiringSoon, true), (.expired, false), (.revoked, false)] {
			let steps = SetupRules.steps(for: SetupRules.State(certificate: health))
			XCTAssertEqual(steps.first?.isDone, isDone)
		}
	}

	/// On cellular the VPN can be on while the device doesn't answer. That's still set up.
	func testVPNCountsWhenOnButUnreachable() {
		let steps = SetupRules.steps(for: SetupRules.State(isVPNOn: true))
		XCTAssertEqual(steps.first { $0.kind == .vpn }?.isDone, true)
	}

	func testRecognisesLoopbackVPNInterfaces() {
		XCTAssertTrue(SetupRules.isLoopbackVPN(interface: "utun4", address: "10.7.0.10"))
		XCTAssertTrue(SetupRules.isLoopbackVPN(interface: "utun2", address: "10.7.0.0"))
		XCTAssertFalse(SetupRules.isLoopbackVPN(interface: "en0", address: "10.7.0.10"))
		XCTAssertFalse(SetupRules.isLoopbackVPN(interface: "utun4", address: "10.8.0.2"))
	}

	func testHidesDeviceStepsWhenNothingCanUseThem() {
		let steps = SetupRules.steps(for: SetupRules.State(supportsDeviceTools: false))
		XCTAssertEqual(steps.map(\.kind), [.certificate, .notifications])
	}
}
