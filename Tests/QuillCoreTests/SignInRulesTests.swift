import XCTest
@testable import QuillCore

final class SignInRulesTests: XCTestCase {
	private struct TimedOut: Error {}
	private struct Failed: Error {}

	func testRewritesTheSystemNameAppleRefuses() {
		XCTAssertEqual(
			SignInRules.acceptedClientInfo("<Mac15,7> <macOS;27.0;26A1> <com.apple.AuthKit/1 (com.apple.akd/1.0)>"),
			"<Mac15,7> <Mac OS X;27.0;26A1> <com.apple.AuthKit/1 (com.apple.akd/1.0)>"
		)
		let accepted = "<MacBookPro13,3> <Mac OS X;27.2;26B1> <com.apple.AuthKit/1 (com.apple.akd/1.0)>"
		XCTAssertEqual(SignInRules.acceptedClientInfo(accepted), accepted)
	}

	func testOnlyIdentityRefusalsAreRetried() {
		XCTAssertTrue(SignInRules.isIdentityRefusal(httpStatus: 503))
		XCTAssertTrue(SignInRules.isIdentityRefusal(appleCode: -29004))
		XCTAssertFalse(SignInRules.isIdentityRefusal(httpStatus: 502))
		// Wrong password: trying again could lock the account.
		XCTAssertFalse(SignInRules.isIdentityRefusal(appleCode: -22406))
		XCTAssertFalse(SignInRules.isIdentityRefusal(appleCode: -20970))
	}

	func testRequestsNameTheSameAppAndMacInBothPlaces() {
		XCTAssertEqual(SignInRules.requestHeaders["X-Apple-Client-App-Name"], SignInRules.clientData["capp"])
		XCTAssertEqual(SignInRules.requestHeaders["X-Apple-I-SRL-NO"], SignInRules.clientData["X-Apple-I-SRL-NO"])
		XCTAssertFalse(SignInRules.clientData["capp", default: ""].isEmpty)
	}

	func testStopsTryingIdentities() {
		XCTAssertTrue(SignInRules.canTryAnotherIdentity(tried: 1, elapsed: 5))
		XCTAssertFalse(SignInRules.canTryAnotherIdentity(tried: SignInRules.maxIdentities, elapsed: 5))
		XCTAssertFalse(SignInRules.canTryAnotherIdentity(tried: 1, elapsed: SignInRules.identityWindow))
	}

	func testHeadersAreReusedOnlyBriefly() {
		XCTAssertTrue(SignInRules.canReuseHeaders(age: 5))
		XCTAssertFalse(SignInRules.canReuseHeaders(age: SignInRules.headerLifetime))
		XCTAssertFalse(SignInRules.canReuseHeaders(age: -5))
	}

	func testDeadlineEndsAnOperationThatIgnoresCancellation() async {
		let start = Date()
		do {
			try await withDeadline(0.2, timeoutError: TimedOut()) {
				await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
					DispatchQueue.global().asyncAfter(deadline: .now() + 5) { continuation.resume() }
				}
			}
			XCTFail("Expected a timeout")
		} catch {
			XCTAssertTrue(error is TimedOut)
		}
		XCTAssertLessThan(Date().timeIntervalSince(start), 3)
	}

	func testDeadlinePassesResultsAndErrorsThrough() async throws {
		let value = try await withDeadline(5, timeoutError: TimedOut()) { 7 }
		XCTAssertEqual(value, 7)
		do {
			_ = try await withDeadline(5, timeoutError: TimedOut()) { () async throws -> Int in throw Failed() }
			XCTFail("Expected an error")
		} catch {
			XCTAssertTrue(error is Failed)
		}
	}
}
