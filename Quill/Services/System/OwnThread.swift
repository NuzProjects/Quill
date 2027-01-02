import Foundation

extension Thread {
	/// Runs blocking work on a thread of its own. Calls to the device can block for as long as
	/// an app runs, which would use up the few threads Swift has for everything else.
	static func run<T>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
		try await withCheckedThrowingContinuation { continuation in
			detachNewThread {
				continuation.resume(with: Result { try work() })
			}
		}
	}
}
