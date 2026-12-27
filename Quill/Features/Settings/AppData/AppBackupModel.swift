import SwiftUI
import IDeviceSwift

@MainActor
final class AppBackupModel: ObservableObject {
	/// Shared, so leaving the screen mid-transfer doesn't lose the progress or the result.
	static let shared = AppBackupModel()

	@Published private(set) var backups: [AppDataBackup] = []
	@Published private(set) var apps: [AppDataApp] = []
	@Published private(set) var isLoadingApps = false
	@Published private(set) var appsError: String?
	/// The device turned down the pairing file, so trying again won't help.
	@Published private(set) var needsPairingAgain = false
	/// What the running backup or restore is doing, or nil when idle.
	@Published private(set) var status: String?
	@Published var message: String?

	var isBusy: Bool { status != nil }

	func reload() {
		backups = AppDataStore.backups()
	}

	func loadApps() async {
		guard !isLoadingApps else { return }
		isLoadingApps = true
		defer { isLoadingApps = false }
		appsError = nil
		needsPairingAgain = false
		do {
			try await _prepare()
			#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
			apps = try await Self.background { try JITTunnel().appDataApps() }
			#endif
		} catch {
			DevLog.shared.error(error, while: "Listing apps", category: "App Data")
			appsError = error.localizedDescription
			if case JITError.pairingRefused = error { needsPairingAgain = true }
		}
	}

	func backUp(_ app: AppDataApp) {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		_run(String.localized("Backing up %@…", arguments: app.name)) { progress in
			let unreadable = try AppDataStore.backUp(app, progress: progress)
			let done = String.localized("Backed up %@. Save a copy to Files or iCloud Drive if you're moving to another phone or deleting Quill.", arguments: app.name)
			guard unreadable > 0 else { return done }
			return done + "\n\n" + String.localized("%lld files couldn't be read and were left out.", arguments: Int64(unreadable))
		}
		#endif
	}

	func restore(_ backup: AppDataBackup, into app: AppDataApp) {
		#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
		_run(String.localized("Restoring %@…", arguments: app.name)) { progress in
			try AppDataStore.restore(backup, into: app, progress: progress)
			return String.localized("Restored %@. If it was open, swipe it away and open it again.", arguments: app.name)
		}
		#endif
	}

	func importBackup(_ url: URL) {
		_run(String.localized("Importing…"), needsDevice: false) { _ in
			try AppDataStore.importBackup(url)
			return nil
		}
	}

	func delete(_ backup: AppDataBackup) {
		do { try AppDataStore.delete(backup) }
		catch { message = error.localizedDescription }
		reload()
	}

	private func _run(
		_ title: String,
		needsDevice: Bool = true,
		_ work: @escaping @Sendable (@escaping (String) -> Void) throws -> String?
	) {
		guard !isBusy else { return }
		status = title
		Task {
			UIApplication.shared.isIdleTimerDisabled = true
			defer {
				UIApplication.shared.isIdleTimerDisabled = false
				status = nil
				reload()
			}
			do {
				if needsDevice { try await _prepare() }
				message = try await Self.background {
					try work { text in
						Task { @MainActor [weak self] in
							guard self?.isBusy == true else { return }
							self?.status = text
						}
					}
				}
			} catch JITError.pairingRefused {
				PairingHealth.offer()
			} catch {
				DevLog.shared.error(error, while: title, category: "App Data")
				message = error.localizedDescription
			}
		}
	}

	private func _prepare() async throws {
		guard JITAvailability.isSupported else {
			throw JITError.device(.localized("App data backup needs iOS 17.4 or later on an iPhone or iPad."))
		}
		guard FileManager.default.fileExists(atPath: HeartbeatManager.pairingFile()) else {
			throw JITError.device(.localized("Add a pairing file first, in Settings → Installation Method. Quill uses it to talk to your device."))
		}
		try await VPNConnector.ensureConnected()
	}

	/// The idevice and zip calls block, so they get their own thread instead of one from Swift's pool.
	private nonisolated static func background<T>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
		try await withCheckedThrowingContinuation { continuation in
			Thread.detachNewThread {
				continuation.resume(with: Result { try work() })
			}
		}
	}
}
