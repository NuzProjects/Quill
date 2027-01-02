import UIKit

/// Asks iOS for a little more time to finish an update after Quill is left.
@MainActor
final class UpdateBackgroundLease {
	private var identifier: UIBackgroundTaskIdentifier = .invalid
	init() {
		identifier = UIApplication.shared.beginBackgroundTask(withName: "App Update") { [weak self] in
			Task { @MainActor in self?.end() }
		}
	}
	func end() {
		guard identifier != .invalid else { return }
		UIApplication.shared.endBackgroundTask(identifier)
		identifier = .invalid
	}
}

/// Feeds download progress into an import job (the first 70% of its bar).
final class ImportDownloadProgress: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
	let id: UUID
	init(id: UUID) { self.id = id }
	func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
	func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
		guard totalBytesExpectedToWrite > 0 else { return }
		let fraction = 0.7 * Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
		Task { @MainActor in ImportProgress.shared.update(id, fraction: fraction) }
	}
}
