import SwiftUI
import UniformTypeIdentifiers
import NimbleViews
import NimbleExtensions
import IDeviceSwift

/// Notices when the device stops accepting Quill's pairing file, and offers to pair again.
///
/// Changing the passcode does that. The file is still there and still readable, so the only way to
/// tell is to connect with it. `JITTunnel` reports here how each connection went.
enum PairingHealth {
	// The date of the pairing file each one is about, so a new file starts clean.
	private static let _refusedKey = "Quill.pairingRefused"
	private static let _remindedKey = "Quill.pairingReminded"

	/// The device turned down the pairing file Quill has now.
	static var isRefused: Bool {
		PairingRules.isRefused(file: _fileDate, refused: _date(_refusedKey))
	}

	static func noteRefused() {
		_set(_fileDate, _refusedKey)
	}

	static func noteWorking() {
		_set(nil, _refusedKey)
		_set(nil, _remindedKey)
	}

	/// The install tools say "Missing Pairing" for anything that kept them from connecting. When a
	/// file is there, this connects once more to find out if the pairing was the reason.
	static func diagnose(_ error: Error) async -> Error {
		guard
			_fileDate != nil,
			InstallErrorExplainer.rawMessage(for: error).contains("Missing Pairing"),
			// With the VPN off, connecting would only wait for a long time.
			VPNConnector.isTunnelUp(),
			await _probe()
		else { return error }
		return JITError.pairingRefused
	}

	/// Connects, and returns whether the device refused the pairing.
	private static func _probe() async -> Bool {
		#if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
		return false
		#else
		guard JITAvailability.isSupported else { return false }
		return await withCheckedContinuation { continuation in
			// Connecting blocks, so it gets its own thread instead of one from Swift's pool.
			Thread.detachNewThread {
				do {
					_ = try JITTunnel()
					continuation.resume(returning: false)
				} catch JITError.pairingRefused {
					continuation.resume(returning: true)
				} catch {
					continuation.resume(returning: false)
				}
			}
		}
		#endif
	}

	private static var _fileDate: Date? {
		let attributes = try? FileManager.default.attributesOfItem(atPath: HeartbeatManager.pairingFile())
		return attributes?[.modificationDate] as? Date
	}

	private static func _date(_ key: String) -> Date? {
		UserDefaults.standard.object(forKey: key) as? Date
	}

	private static func _set(_ date: Date?, _ key: String) {
		if let date { UserDefaults.standard.set(date, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
	}

	// MARK: - Checking when Quill opens

	@MainActor private static var _isChecking = false
	@MainActor private static var _lastCheck: Date?

	/// Tries the pairing when Quill opens and says so once if it stopped working. Does nothing
	/// without a pairing file, or while the VPN is off.
	@MainActor
	static func check() async {
		guard !_isChecking, JITAvailability.isSupported, _fileDate != nil else { return }
		if let _lastCheck, Date().timeIntervalSince(_lastCheck) < 60 * 60 { return }
		_isChecking = true
		defer { _isChecking = false }

		// The VPN can take a moment to come back after Quill was closed.
		var isUp = false
		for _ in 0..<5 {
			try? await Task.sleep(nanoseconds: 4_000_000_000)
			guard UIApplication.shared.applicationState == .active else { return }
			isUp = await Task.detached { VPNConnector.isTunnelUp() }.value
			if isUp { break }
		}
		guard isUp, !_isDeviceBusy else { return }
		_lastCheck = Date()
		guard await _probe() else { return }
		DevLog.shared.log(.warning, "The device no longer accepts the pairing file", category: "Device")

		// Only over the main screen. Anything open now shows the problem itself when it needs the device.
		guard
			let file = _fileDate, _date(_remindedKey) != file,
			UIApplication.shared.applicationState == .active,
			let top = UIApplication.topViewController(), top.presentingViewController == nil
		else {
			_lastCheck = nil
			return
		}
		offer()
	}

	@MainActor
	private static var _isDeviceBusy: Bool {
		JITManager.shared.isBusy || AppBackupModel.shared.isBusy || AutoRefresher.shared.isRunning
	}

	// MARK: - Pairing again

	/// "Pair Again", or importing a file where iOS can't pair without a computer.
	static var actionTitle: String {
		OnDevicePairing.isSupported ? .localized("Pair Again") : .localized("Import New Pairing File")
	}

	@MainActor
	static func offer() {
		_set(_fileDate, _remindedKey)
		UIAlertController.showAlert(
			title: .localized("Pair Again"),
			message: JITError.pairingRefused.localizedDescription,
			actions: [
				UIAlertAction(title: .localized("Not Now"), style: .cancel),
				UIAlertAction(title: actionTitle, style: .default) { _ in
					// Give the alert time to go away.
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { _pairAgain() }
				}
			]
		)
	}

	@MainActor
	private static func _pairAgain() {
		guard let top = UIApplication.topViewController() else { return }
		guard OnDevicePairing.isSupported else {
			let importer = FileImporterRepresentableView(
				allowedContentTypes: [.xmlPropertyList, .plist, .mobiledevicepairing],
				onDocumentsPicked: { urls in
					if let url = urls.first { FR.movePairing(url) }
				}
			)
			.ignoresSafeArea()
			top.present(UIHostingController(rootView: importer), animated: true)
			return
		}
		top.present(PairingSheetController.make(), animated: true)
	}
}

/// The pairing sheet for when no screen of Quill's is there to show it.
private final class PairingSheetController: UIHostingController<AnyView> {
	static func make() -> PairingSheetController {
		let controller = PairingSheetController(rootView: AnyView(EmptyView()))
		controller.rootView = AnyView(
			NavigationView {
				OnDevicePairingView { [weak controller] in controller?.dismiss(animated: true) }
			}
			.navigationViewStyle(.stack)
		)
		return controller
	}

	override func viewDidDisappear(_ animated: Bool) {
		super.viewDidDisappear(animated)
		if isBeingDismissed { OnDevicePairing.shared.stop() }
	}
}
