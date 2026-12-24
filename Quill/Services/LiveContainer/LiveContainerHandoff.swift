import Foundation
import UIKit
import IDeviceSwift
import Vapor

/// Packs a Library app into an IPA and hands it to LiveContainer. LiveContainer can't read
/// Quill's files, so Quill serves the IPA to it on 127.0.0.1 and stays awake until it's fetched.
@MainActor
final class LiveContainerHandoff: ObservableObject {
	static let shared = LiveContainerHandoff()
	private static let _website = "https://github.com/LiveContainer/LiveContainer"

	/// UUIDs of the apps being packed.
	@Published private(set) var busy: Set<String> = []

	private var _server: Application?
	private var _workDir: URL?
	private var _session = UUID()
	private var _backgroundTask = UIBackgroundTaskIdentifier.invalid

	private init() {}

	func open(_ app: AppInfoPresentable) {
		let id = app.uuid ?? ""
		// One at a time: LiveContainer ignores a second install while one is running.
		guard busy.isEmpty else { return }
		busy.insert(id)

		Task {
			defer { busy.remove(id) }
			do {
				let handler = ArchiveHandler(app: app, viewModel: InstallerStatusViewModel())
				try await handler.move()
				try await _serve(try await handler.archive(), name: LiveContainerLink.fileName(for: app.name))
			} catch {
				_stop()
				DevLog.shared.error(error, while: "Sending app to LiveContainer", category: "Install")
				UIAlertController.showAlertWithOk(
					title: .localized("Open in LiveContainer"),
					message: error.localizedDescription
				)
			}
		}
	}

	private func _serve(_ ipa: URL, name: String) async throws {
		_stop()
		_workDir = ipa.deletingLastPathComponent()
		let session = _session
		let path = "/\(UUID().uuidString)/\(name)"
		let port = try _startServer(file: ipa, path: path, session: session)

		guard
			let download = URL(string: "http://127.0.0.1:\(port)\(path)"),
			let link = LiveContainerLink.installURL(downloading: download)
		else { throw HandoffError.unavailable }

		_stayAwake()

		guard await UIApplication.shared.open(link) else {
			_stop()
			UIAlertController.showAlertWithOk(
				title: .localized("LiveContainer Isn't Installed"),
				message: String.localized("Install LiveContainer first, then try again. You can get it from:") + "\n" + Self._website
			)
			return
		}

		// Give up if LiveContainer never asks for the file.
		_stop(after: 600, session: session)
	}

	private func _startServer(file: URL, path: String, session: UUID) throws -> Int {
		var lastError: Error = HandoffError.unavailable
		for _ in 0..<5 {
			let port = Int.random(in: 8001...9000)
			let server = Application(ServerInstaller.env)
			server.threadPool = .init(numberOfThreads: 1)
			server.http.server.configuration.address = .hostname("127.0.0.1", port: port)
			server.get("**") { [weak self] req -> Response in
				guard req.url.path == path else { return Response(status: .notFound) }
				return req.fileio.streamFile(at: file.path) { result in
					guard case .success = result else { return }
					// A short grace period, in case LiveContainer asks again.
					Task { @MainActor in self?._stop(after: 30, session: session) }
				}
			}
			do {
				try server.server.start()
				_server = server
				return port
			} catch {
				lastError = error
				server.shutdown()
			}
		}
		throw lastError
	}

	private func _stayAwake() {
		_backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "LiveContainer handoff") { [weak self] in
			Task { @MainActor in self?._endBackgroundTask() }
		}
		#if !targetEnvironment(macCatalyst)
		BackgroundAudioManager.shared.start()
		#endif
	}

	private func _endBackgroundTask() {
		guard _backgroundTask != .invalid else { return }
		UIApplication.shared.endBackgroundTask(_backgroundTask)
		_backgroundTask = .invalid
	}

	private func _stop(after seconds: UInt64, session: UUID) {
		Task {
			try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
			// A newer handoff has its own server; leave it alone.
			if session == _session { _stop() }
		}
	}

	private func _stop() {
		_session = UUID()
		let wasRunning = _server != nil
		_server?.server.shutdown()
		_server?.shutdown()
		_server = nil

		if let _workDir { try? FileManager.default.removeItem(at: _workDir) }
		_workDir = nil

		_endBackgroundTask()
		#if !targetEnvironment(macCatalyst)
		// Downloads and signing share the silent audio; only stop it when neither needs it.
		if wasRunning, DownloadManager.shared.downloads.isEmpty, !SigningProgress.shared.jobs.contains(where: { $0.stage.isActive }) {
			BackgroundAudioManager.shared.stop()
		}
		#endif
	}

	enum HandoffError: LocalizedError {
		case unavailable
		var errorDescription: String? { .localized("Quill couldn't pass the app to LiveContainer. Close and reopen Quill, then try again.") }
	}
}
