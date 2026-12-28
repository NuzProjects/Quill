import Foundation

/// The parts of Apple ID sign-in that need no network: what counts as Apple refusing the helper's
/// identity, how long to keep trying, and a time limit that always ends. The work is in `AppleIDAnisette`
/// and `AppleIDGrandSlam`.
enum SignInRules {
	/// Apple refuses some new identities at random, so one refusal says little about the next.
	static let maxIdentities = 6
	/// No new identity is started after this many seconds.
	static let identityWindow: TimeInterval = 75
	/// Apple accepts the same one-time headers for about a minute. Asking for new ones before every
	/// request made each step wait on the helper server.
	static let headerLifetime: TimeInterval = 30

	/// The app and Mac each request says it comes from. Since 2026-12-25 Apple answers -20970 ("account information
	/// was entered incorrectly") to a sign-in that names no app, before it looks at the account.
	static let appName = "Xcode"
	/// Has to be the same while setting up an identity and signing in with it, or Apple may refuse it with -29004.
	static let serialNumber = "C02LKHBBFD57"
	static let requestHeaders = [
		"X-Apple-Client-App-Name": appName,
		"X-Apple-I-Client-Bundle-Id": "com.apple.dt.Xcode",
		"X-Apple-App-Info": "com.apple.gs.xcode.auth",
		"X-Apple-I-SRL-NO": serialNumber
	]
	/// The same, inside the body of a password request.
	static let clientData = ["capp": appName, "X-Apple-I-SRL-NO": serialNumber]

	/// Apple answers 503 to a system written "macOS", which some helper servers still send.
	static func acceptedClientInfo(_ clientInfo: String) -> String {
		clientInfo.replacingOccurrences(of: "<macOS;", with: "<Mac OS X;")
	}

	/// Whether Apple turned down the identity from the helper server, and not the Apple ID or password.
	static func isIdentityRefusal(httpStatus: Int? = nil, appleCode: Int? = nil) -> Bool {
		httpStatus == 503 || appleCode == -29004
	}

	static func canTryAnotherIdentity(tried: Int, elapsed: TimeInterval) -> Bool {
		tried < maxIdentities && elapsed < identityWindow
	}

	static func canReuseHeaders(age: TimeInterval) -> Bool {
		age >= 0 && age < headerLifetime
	}
}

/// Runs `operation`, or throws `timeoutError` once `seconds` pass. Unlike a task group, it doesn't wait for
/// the operation to notice it was cancelled: a WebSocket's `receive()` may never return.
func withDeadline<T>(_ seconds: TimeInterval, timeoutError: Error, operation: @escaping () async throws -> T) async throws -> T {
	let once = _FirstResult<T>()
	return try await withCheckedThrowingContinuation { continuation in
		once.set(continuation)
		let work = Task {
			do { once.finish(.success(try await operation())) } catch { once.finish(.failure(error)) }
		}
		DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
			once.finish(.failure(timeoutError))
			work.cancel()
		}
	}
}

private final class _FirstResult<T>: @unchecked Sendable {
	private let _lock = NSLock()
	private var _continuation: CheckedContinuation<T, Error>?

	func set(_ continuation: CheckedContinuation<T, Error>) {
		_lock.lock()
		_continuation = continuation
		_lock.unlock()
	}

	func finish(_ result: Result<T, Error>) {
		_lock.lock()
		let continuation = _continuation
		_continuation = nil
		_lock.unlock()
		continuation?.resume(with: result)
	}
}
