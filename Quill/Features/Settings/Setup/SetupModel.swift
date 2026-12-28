import SwiftUI
import UserNotifications
import IDeviceSwift

/// Reads where setup stands, for the checklist and its row in Settings.
@MainActor
final class SetupModel: ObservableObject {
	@Published private(set) var state = SetupRules.State()
	@Published private(set) var certificateName: String?
	/// False until the VPN and notifications have been asked about once.
	@Published private(set) var hasChecked = false

	var steps: [SetupRules.Step] { SetupRules.steps(for: state) }

	func refresh() async {
		let certificate = CertificateExpiry.selected
		certificateName = certificate.map { $0.nickname ?? Storage.shared.getProvisionFileDecoded(for: $0)?.TeamName ?? .localized("Unknown") }
		var new = state
		new.certificate = certificate.map { CertificateRules.health(of: $0.snapshot) }
		new.usesIdevice = UserDefaults.standard.integer(forKey: "Feather.installationMethod") == 1
		new.supportsDeviceTools = JITAvailability.isSupported
		new.isPaired = FileManager.default.fileExists(atPath: HeartbeatManager.pairingFile()) && !PairingHealth.isRefused
		state = new

		let settings = await UNUserNotificationCenter.current().notificationSettings()
		state.notificationsAllowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional

		LoopbackVPN.shared.startIfEnabled()
		state.isVPNOn = VPNConnector.isVPNOn()
		// The check blocks while it tries to connect.
		state.isDeviceReachable = await Task.detached { VPNConnector.isTunnelUp() }.value
		hasChecked = true
	}
}
