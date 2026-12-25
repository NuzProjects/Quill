import XCTest
@testable import QuillCore

/// The initiation and data packets were sent by wireguard-go. The expected answers came from a
/// reference responder that wireguard-go accepted, run with the same ephemeral key and index.
final class WireGuardLoopbackTests: XCTestCase {
	private let initiation = "010000004589ba3a01c0a2075d01c983c6645c9385ce0ee11ab330363b2c67dc0d19e1611c9cf910998a9a321f6d5624d9a083346cd5684a800a11368c55ecf88ebb2e77e4432e168982c84b3adfafa768c2e2d6d5f038e4150e8bd6ece046c8aa0a651de36fb8f8835879635d69967eb2acc2e368a95d6607ac601808905aee37975d4100000000000000000000000000000000"
	private let response = "020000002a0000004589ba3a07a37cbc142093c8b755dc1b10e86cb426374ad16aa853ed0bdfc0b2b86d1c7c198b67e5dad46f10713ccdc72c81472d593f2ecf108962eebd8f5a5305d4a83600000000000000000000000000000000"
	private let ping = "040000002a000000000000000000000005198d5600a7e7e2ea3ee07b15180648985aba931b0eda368af8442080738c01572b43234616d79a02cbe6635209aed1"
	private let pong = "040000004589ba3a000000000000000097c279d632d88cc99e6d76c6140f8ad0be787edeb4d6d60b11af18186c52aa39c7667183fe0ee06b19e1ff6ee84127eb"

	private func responder() -> WireGuardLoopback {
		WireGuardLoopback(ephemeral: { Data(1...32) }, index: { 42 })
	}

	private func data(_ hex: String) -> Data {
		var bytes = Data()
		var rest = Substring(hex)
		while !rest.isEmpty {
			bytes.append(UInt8(rest.prefix(2), radix: 16)!)
			rest = rest.dropFirst(2)
		}
		return bytes
	}

	func testBLAKE2sMatchesReference() {
		XCTAssertEqual(BLAKE2s.hash(Data()), data("69217a3079908094e11121d042354a7c1f55b6482ca1a51e1b250dfd1ed0eef9"))
		XCTAssertEqual(BLAKE2s.hash(Data("abc".utf8)), data("508c5e8c327c14e2e1a72ba34eeb452f37458b209ed63a294d999b4c86675982"))
		XCTAssertEqual(BLAKE2s.hash(Data(0..<200)), data("6d244e1a06ce4ef578dd0f63aff0936706735119ca9c8d22d86c801414ab9741"))
		XCTAssertEqual(BLAKE2s.hash(Data(0..<65), key: Data(0..<32), length: 16), data("811ff8686d23a435ecbd0bdafcd27b1b"))
	}

	func testAnswersHandshakeAndReflectsPacket() {
		let loopback = responder()
		XCTAssertEqual(loopback.reply(to: data(initiation)), data(response))
		XCTAssertEqual(loopback.reply(to: data(ping)), data(pong))
	}

	func testIgnoresWhatItDidNotAgreeTo() {
		let loopback = responder()
		XCTAssertNil(loopback.reply(to: data(ping)), "data before a handshake")
		var tampered = data(initiation)
		tampered[50] ^= 1
		XCTAssertNil(loopback.reply(to: tampered))
		XCTAssertNil(loopback.reply(to: Data()))
		XCTAssertNotNil(loopback.reply(to: data(initiation)))
		var forged = data(ping)
		forged[forged.count - 1] ^= 1
		XCTAssertNil(loopback.reply(to: forged))
	}

	func testConfigurationPointsAtThisDevice() {
		let config = WireGuardLoopback.configuration
		XCTAssertTrue(config.contains("Endpoint = 127.0.0.1:51820"))
		XCTAssertTrue(config.contains("AllowedIPs = 10.7.0.1/32"))
		XCTAssertTrue(config.contains("PrivateKey = cH5vqRZSfbfolc0YA+xP9qcvrfQhn4lX+lDX39/5VVo="))
		XCTAssertTrue(config.contains("PublicKey = foHkFSDmi3we6yewwhR+Fjatc2JhejM0aS4xEJqe9CI="))
	}
}
