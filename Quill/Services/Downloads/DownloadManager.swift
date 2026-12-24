import Foundation
import Combine
import UIKit
import BackgroundTasks

class Download: ObservableObject, Identifiable, @unchecked Sendable {
	@Published var displayName: String?
	@Published var appIcon: UIImage?
	var iconURL: URL?
	@Published var progress: Double = 0.0
	@Published var bytesDownloaded: Int64 = 0
	@Published var totalBytes: Int64 = 0
	@Published var unpackageProgress: Double = 0.0

	var overallProgress: Double {
		onlyArchiving
		? unpackageProgress
		: (0.3 * unpackageProgress) + (0.7 * progress)
	}

	var task: URLSessionDownloadTask?
	var resumeData: Data?

	let id: String
	let url: URL
	let fileName: String
	let onlyArchiving: Bool
	var sourceProvenance: SourceAppProvenance?

	init(
		id: String,
		url: URL,
		onlyArchiving: Bool = false,
		sourceProvenance: SourceAppProvenance? = nil
	) {
		self.id = id
		self.url = url
		self.onlyArchiving = onlyArchiving
		self.sourceProvenance = sourceProvenance
		self.fileName = url.lastPathComponent
	}
}

class DownloadManager: NSObject, ObservableObject {
	static let shared = DownloadManager()

	@Published var downloads: [Download] = []

	var manualDownloads: [Download] {
		downloads.filter { isManualDownload($0.id) }
	}

	private var _session: URLSession!

	#if !targetEnvironment(macCatalyst)
	private func _updateBackgroundAudioState() {
		if #unavailable(iOS 26.0){
			if !downloads.isEmpty {
				BackgroundAudioManager.shared.start()
			} else  {
				BackgroundAudioManager.shared.stop()
			}
		}
	}
	#endif

	override init() {
		super.init()
		let configuration = URLSessionConfiguration.default
		_session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
	}

	func startDownload(
		from url: URL,
		id: String = UUID().uuidString,
		sourceProvenance: SourceAppProvenance? = nil
	) -> Download {
		let requestHasSourceProvenance = sourceProvenance != nil
		if let existingDownload = downloads.first(where: {
			$0.url == url && ($0.sourceProvenance != nil) == requestHasSourceProvenance
		}) {
			resumeDownload(existingDownload)
			return existingDownload
		}

		let download = Download(id: id, url: url, sourceProvenance: sourceProvenance)

		let task = _session.downloadTask(with: url)
		download.task = task
		task.resume()

		downloads.append(download)

		#if !targetEnvironment(macCatalyst)
		if #available(iOS 26.0, *) {
			BackgroundTaskManager.shared.startTask(for: id, filename: url.lastPathComponent)
		} else {
			_updateBackgroundAudioState()
		}
		#endif

		return download
	}

	func startArchive(
		from url: URL,
		id: String = UUID().uuidString
	) -> Download {
		let download = Download(id: id, url: url, onlyArchiving: true)
		downloads.append(download)

		#if !targetEnvironment(macCatalyst)
		_updateBackgroundAudioState()
		#endif

		return download
	}

	func resumeDownload(_ download: Download) {
		if let resumeData = download.resumeData {
			let task = _session.downloadTask(withResumeData: resumeData)
			download.task = task
			task.resume()

			#if !targetEnvironment(macCatalyst)
			_updateBackgroundAudioState()
			#endif
		} else if let url = download.task?.originalRequest?.url {
			let task = _session.downloadTask(with: url)
			download.task = task
			task.resume()

			#if !targetEnvironment(macCatalyst)
			_updateBackgroundAudioState()
			#endif
		}
	}

	func cancelDownload(_ download: Download) {
		download.task?.cancel()

		if let index = downloads.firstIndex(where: { $0.id == download.id }) {
			downloads.remove(at: index)

			#if !targetEnvironment(macCatalyst)
			_updateBackgroundAudioState()

			if #available(iOS 26.0, *) {
				BackgroundTaskManager.shared.stopTask(for: download.id, success: false)
			}
			#endif
		}
	}

	func isManualDownload(_ string: String) -> Bool {
		return string.contains("QuillManualDownload") || string.contains("FeatherManualDownload")
	}

	func getDownload(by id: String) -> Download? {
		return downloads.first(where: { $0.id == id })
	}

	func getDownloadIndex(by id: String) -> Int? {
		return downloads.firstIndex(where: { $0.id == id })
	}

	func getDownloadTask(by task: URLSessionDownloadTask) -> Download? {
		return downloads.first(where: { $0.task == task })
	}
}

extension DownloadManager: URLSessionDownloadDelegate {
	func handlePachageFile(url: URL, dl: Download) throws {
		FR.handlePackageFile(url, download: dl) { err in
			// The import works on its own copy. Only a download's own folder is removed:
			// files picked in Files share theirs with the others picked alongside.
			let folder = url.deletingLastPathComponent()
			if folder.deletingLastPathComponent().lastPathComponent == "QuillDownloads" {
				try? FileManager.default.removeItem(at: folder)
			}
			if err != nil {
				let generator = UINotificationFeedbackGenerator()
				generator.notificationOccurred(.error)
			}

			DispatchQueue.main.asyncAfter(deadline: .now() + (err == nil ? 0.7 : 0)) {
				if let index = DownloadManager.shared.getDownloadIndex(by: dl.id) {
					DownloadManager.shared.downloads.remove(at: index)

					#if !targetEnvironment(macCatalyst)
					if #available(iOS 26.0, *) {
						BackgroundTaskManager.shared.updateProgress(for: dl.id, progress: 1.0)
					}

					self._updateBackgroundAudioState()
					#endif
				}
			}
		}
	}

	private func _fail(_ download: Download, message: String) {
		guard let index = getDownloadIndex(by: download.id) else { return }
		downloads.remove(at: index)
		#if !targetEnvironment(macCatalyst)
		if #available(iOS 26.0, *) {
			BackgroundTaskManager.shared.stopTask(for: download.id, success: false)
		}
		_updateBackgroundAudioState()
		#endif
		UINotificationFeedbackGenerator().notificationOccurred(.error)
		UIAlertController.showAlertWithOk(title: .localized("Download Failed"), message: message)
	}

	func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
		guard let download = getDownloadTask(by: downloadTask) else { return }

		if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
			DevLog.shared.log(.error, "Downloading \(download.fileName) failed: HTTP \(http.statusCode)", category: "Downloads")
			_fail(download, message: .localized("Couldn't download %@. The link may be broken or expired.", arguments: download.fileName))
			return
		}

		let tempDirectory = FileManager.default.temporaryDirectory
		// A folder per download: two files often share a name like "app.ipa".
		let customTempDir = tempDirectory.appendingPathComponent("QuillDownloads/" + UUID().uuidString, isDirectory: true)

		do {
			try FileManager.default.createDirectoryIfNeeded(at: customTempDir)

			let suggestedFileName = downloadTask.response?.suggestedFilename ?? download.fileName
			let destinationURL = customTempDir.appendingPathComponent((suggestedFileName as NSString).lastPathComponent)

			try FileManager.default.removeFileIfNeeded(at: destinationURL)
			try FileManager.default.moveItem(at: location, to: destinationURL)

			try handlePachageFile(url: destinationURL, dl: download)
		} catch {
			DevLog.shared.error(error, while: "Handling downloaded file", category: "Downloads")
			_fail(download, message: error.localizedDescription)
		}
	}

	func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
		guard let download = getDownloadTask(by: downloadTask) else { return }

		DispatchQueue.main.async {
			download.progress = totalBytesExpectedToWrite > 0
			? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
			: 0
			download.bytesDownloaded = totalBytesWritten
			download.totalBytes = totalBytesExpectedToWrite

			#if !targetEnvironment(macCatalyst)
			if #available(iOS 26.0, *) {
				BackgroundTaskManager.shared.updateProgress(for: download.id, progress: download.overallProgress)
			}
			#endif
		}
	}

	func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
		if let error, (error as NSError).code != NSURLErrorCancelled {
			DevLog.shared.error(error, while: "Downloading \(task.originalRequest?.url?.lastPathComponent ?? "file")", category: "Downloads")
		}
		guard
			let error,
			let downloadTask = task as? URLSessionDownloadTask,
			let download = getDownloadTask(by: downloadTask)
		else {
			return
		}

		if (error as NSError).code == NSURLErrorCancelled {
			if let index = getDownloadIndex(by: download.id) { downloads.remove(at: index) }
			return
		}
		_fail(download, message: error.localizedDescription)
	}
}
