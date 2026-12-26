import XCTest
@testable import QuillCore

final class CertificateRulesTests: XCTestCase {
	private let now = Date(timeIntervalSince1970: 1_800_000_000)

	private func cert(_ id: String, days: Double, revoked: Bool = false, appleID: Bool = false) -> CertificateSnapshot {
		CertificateSnapshot(id: id, expiration: now.addingTimeInterval(days * 86400), revoked: revoked, isAppleID: appleID)
	}

	private func health(_ certificate: CertificateSnapshot) -> CertificateHealth {
		CertificateRules.health(of: certificate, now: now)
	}

	private func replacement(_ old: CertificateSnapshot, _ others: [CertificateSnapshot], selected: String? = nil) -> String? {
		CertificateRules.replacement(for: old, candidates: [old] + others, selectedID: selected, now: now)?.id
	}

	func testHealth() {
		XCTAssertEqual(health(cert("a", days: 100)), .good)
		XCTAssertEqual(health(cert("a", days: 13)), .expiringSoon)
		XCTAssertEqual(health(cert("a", days: -1)), .expired)
		XCTAssertEqual(health(cert("a", days: 100, revoked: true)), .revoked)
	}

	func testAppleIDWarnsOnlyInTheLastTwoDays() {
		XCTAssertEqual(health(cert("a", days: 6, appleID: true)), .good)
		XCTAssertEqual(health(cert("a", days: 1, appleID: true)), .expiringSoon)
	}

	func testAppleIDRenewsItselfUnlessRevoked() {
		XCTAssertEqual(replacement(cert("a", days: -1, appleID: true), [cert("b", days: 100)]), "a")
		XCTAssertEqual(replacement(cert("a", days: 3, revoked: true, appleID: true), [cert("b", days: 100)]), "b")
	}

	func testPrefersTheSelectedCertificateThenTheLongestLasting() {
		let old = cert("old", days: 3)
		let others = [cert("b", days: 50), cert("c", days: 200)]
		XCTAssertEqual(replacement(old, others, selected: "b"), "b")
		XCTAssertEqual(replacement(old, others, selected: "old"), "c")
	}

	func testSkipsCertificatesThatWouldNotHelp() {
		let others = [cert("revoked", days: 100, revoked: true), cert("expired", days: -2), cert("soon", days: 5), cert("apple", days: 6, appleID: true)]
		XCTAssertNil(replacement(cert("old", days: 3), others))
		XCTAssertEqual(replacement(cert("old", days: 3), others, selected: "apple"), "apple")
	}

	func testIdentifierMatchingTheProfile() {
		let match = { CertificateRules.bundleIdentifier(matching: $0, original: "com.other.game") }
		XCTAssertEqual(match("ABCDE12345.com.seller.app"), "com.seller.app")
		XCTAssertEqual(match("ABCDE12345.com.seller.*"), "com.seller.game")
		XCTAssertNil(match("ABCDE12345.*"))
		XCTAssertEqual(CertificateRules.bundleIdentifier(matching: "ABCDE12345.com.other.*", original: "com.other.game"), "com.other.game")
	}
}
