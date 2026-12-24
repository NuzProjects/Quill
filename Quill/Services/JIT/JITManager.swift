import UIKit
import IDeviceSwift

/// Turns JIT on for one app at a time: mounts the developer disk image, opens the app
/// suspended, attaches a debugger to it and lets it go.
@MainActor
final class JITManager: ObservableObject {
	static let shared = JITManager()

	enum Phase: Equatable {
		case idle
		case connecting
		case downloading
		case mounting
		case opening
		/// The script is attached and answering the app's requests.
		case waiting
	}

	@Published private(set) var phase: Phase = .idle
	@Published private(set) var activeApp: JITApp?

	var isBusy: Bool { activeApp != nil }

	private var _pid: UInt64 = 0

	private init() {}

	func apps() async throws -> [JITApp] {
		try await _prepare()
		#if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
		throw JITError.unsupported
		#else
		return try await Self.background { try JITTunnel().debuggableApps() }
		#endif
	}

	func enable(_ app: JITApp) async throws {
		guard !isBusy else { return }
		activeApp = app
		phase = .connecting
		defer {
			activeApp = nil
			phase = .idle
			_pid = 0
		}

		DevLog.shared.log(.info, "Enabling JIT for \(app.bundleID)", category: "JIT")
		do {
			try await _prepare()
			try await _enable(app)
			DevLog.shared.log(.info, "JIT enabled for \(app.bundleID)", category: "JIT")
		} catch {
			DevLog.shared.error(error, while: "Enabling JIT", category: "JIT")
			throw error
		}
	}

	/// Closes the app being worked on, which also ends a script that's still waiting.
	func stop() {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		let pid = _pid
		guard pid != 0 else { return }
		DispatchQueue.global(qos: .userInitiated).async {
			try? JITSession.kill(pid: pid)
		}
		#endif
	}

	private func _prepare() async throws {
		guard JITAvailability.isSupported else { throw JITError.unsupported }
		guard FileManager.default.fileExists(atPath: HeartbeatManager.pairingFile()) else {
			throw JITError.noPairingFile
		}
		try await VPNConnector.ensureConnected()
	}

	private func _enable(_ app: JITApp) async throws {
		#if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
		throw JITError.unsupported
		#else
		if try await !Self.background({ try JITTunnel().isDiskImageMounted() }) {
			phase = .downloading
			try await JITDiskImage.downloadIfNeeded()
			phase = .mounting
			do {
				try await Self.background {
					try JITTunnel().mountDiskImage()
				}
			} catch {
				JITDiskImage.remove()
				throw JITError.diskImage(error.localizedDescription)
			}
		}

		// Opening the app sends Quill to the background, so keep it running until the debugger is done.
		#if !targetEnvironment(macCatalyst)
		BackgroundAudioManager.shared.start()
		#endif
		let task = UIApplication.shared.beginBackgroundTask(withName: "Quill.JIT")
		defer {
			BackgroundAudioManager.shared.stop()
			UIApplication.shared.endBackgroundTask(task)
		}

		phase = .opening
		let usesScript = JITTXM.isPresent
		try await Self.background {
			// A new tunnel: the debug services only show up once the image is mounted.
			let session = try JITSession()
			let pid = try session.launchSuspended(app.bundleID)
			Task { @MainActor in
				self._pid = pid
				if usesScript { self.phase = .waiting }
			}
			try session.attach(pid: pid, usesScript: usesScript)
		}
		#endif
	}

	/// The idevice calls block, some for as long as the app runs, so they get their own thread
	/// instead of one from Swift's pool.
	private nonisolated static func background<T>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
		try await withCheckedThrowingContinuation { continuation in
			Thread.detachNewThread {
				continuation.resume(with: Result { try work() })
			}
		}
	}
}
