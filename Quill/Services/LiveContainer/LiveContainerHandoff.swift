import Foundation
import UIKit
import IDeviceSwift
import Vapor

/// Packs a Library app into an IPA and hands it to LiveContainer. LiveContainer can't read
/// Quill's files, so Quill serves the IPA to it on 127.0.0.1 and stays awake until it's fetched.
@MainActor
final class LiveContainerHandoff: ObservableObject {
	static let shared = LiveContainerHandoff()
	static let website = "https://github.com/LiveContainer/LiveContainer"
	static let releasesURL = URL(string: "\(website)/releases")!

	/// Whether LiveContainer is installed and can receive a hand-off. Needs `livecontainer`
	/// in LSApplicationQueriesSchemes (Info.plist) or this always returns false.
	static var isInstalled: Bool {
		guard let url = URL(string: "livecontainer://") else { return false }
		return UIApplication.shared.canOpenURL(url)
	}

	/// UUIDs of the app being packed right now.
	@Published private(set) var busy: Set<String> = []
	/// UUIDs waiting their turn, in order. LiveContainer installs one at a time, so extra
	/// taps queue and start when the user returns to Quill from LiveContainer.
	@Published private(set) var queued: [String] = []

	private var _pending: [AppInfoPresentable] = []
	private var _server: Application?
	private var _workDir: URL?
	private var _session = UUID()
	private var _backgroundTask = UIBackgroundTaskIdentifier.invalid

	private init() {
		NotificationCenter.default.addObserver(
			forName: UIApplication.didBecomeActiveNotification,
			object: nil,
			queue: .main
		) { [weak self] _ in
			Task { @MainActor in self?._pump() }
		}
	}

	/// Opens LiveContainer's releases so the person can install it.
	static func getLiveContainer() {
		UIApplication.shared.open(releasesURL)
	}

	/// Whether `app` is currently being packed or waiting in the queue.
	func isActive(_ app: AppInfoPresentable) -> Bool {
		let id = app.uuid ?? ""
		return busy.contains(id) || queued.contains(id)
	}

	func open(_ app: AppInfoPresentable) {
		guard Self.isInstalled else {
			_offerGetLiveContainer()
			return
		}

		let id = app.uuid ?? ""
		guard !isActive(app) else { return }

		// LiveContainer installs one app at a time. If one is already going, wait until the
		// person comes back to Quill (didBecomeActive) before starting the next.
		if busy.isEmpty && _pending.isEmpty {
			_start(app)
		} else {
			_pending.append(app)
			queued.append(id)
		}
	}

	private func _pump() {
		guard busy.isEmpty, !_pending.isEmpty else { return }
		// The previous hand-off has finished (LiveContainer returned us to the foreground);
		// tear down any lingering server before starting the next.
		_stop()
		let next = _pending.removeFirst()
		queued.removeAll { $0 == (next.uuid ?? "") }
		_start(next)
	}

	private func _start(_ app: AppInfoPresentable) {
		let id = app.uuid ?? ""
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

	private func _offerGetLiveContainer() {
		let alert = UIAlertController(
			title: .localized("LiveContainer Isn't Installed"),
			message: .localized("LiveContainer runs apps without installing them, so they don't count against Apple's 3-app limit. Install it, then try again."),
			preferredStyle: .alert
		)
		alert.addAction(UIAlertAction(title: .localized("Get LiveContainer"), style: .default) { _ in
			Self.getLiveContainer()
		})
		alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel))
		UIApplication.topViewController()?.present(alert, animated: true)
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
			_offerGetLiveContainer()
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
