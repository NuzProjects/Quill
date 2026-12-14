import UIKit
import IDeviceSwift

/// Makes sure the LocalDevVPN loopback tunnel is up before an idevice install.
///
/// iOS doesn't let one app switch on another app's VPN, so Quill can't connect it silently.
/// What it can do is ask LocalDevVPN to connect through its `enable` link, which brings
/// LocalDevVPN forward, connects, and sends you back to Quill. Quill then carries on with the install.
enum VPNConnector {
	static let enabledKey = "Feather.autoConnectVPN"

	enum VPNError: LocalizedError {
		case notInstalled
		case timedOut

		var errorDescription: String? {
			switch self {
			case .notInstalled:
				return String.localized("LocalDevVPN isn't installed, so Quill couldn't connect it. Install LocalDevVPN, connect it, then try again.")
			case .timedOut:
				return String.localized("LocalDevVPN didn't connect in time. Open LocalDevVPN, tap Connect, then come back and try again.")
			}
		}
	}

	static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

	static var isLocalDevVPNInstalled: Bool {
		guard let url = URL(string: "localdevvpn://") else { return false }
		return UIApplication.shared.canOpenURL(url)
	}

	/// True when Quill can reach the device's loopback tunnel.
	static func isTunnelUp() -> Bool {
		HeartbeatManager.shared.checkSocketConnection().isConnected
	}

	/// Does nothing when Auto-VPN Connection is off or the tunnel is already up.
	/// Otherwise opens LocalDevVPN and waits (up to `timeout` seconds) for the tunnel to come up.
	static func ensureConnected(timeout: TimeInterval = 30) async throws {
		guard isEnabled else { return }
		if isTunnelUp() { return }

		let installed = await MainActor.run { isLocalDevVPNInstalled }
		guard installed else { throw VPNError.notInstalled }

		DevLog.shared.log(.info, "Tunnel is down, asking LocalDevVPN to connect", category: "Install")
		await MainActor.run {
			if let url = URL(string: "localdevvpn://enable?scheme=feather") {
				UIApplication.shared.open(url)
			}
		}

		let deadline = Date().addingTimeInterval(timeout)
		while Date() < deadline {
			try await Task.sleep(nanoseconds: 1_000_000_000)
			let active = await MainActor.run { UIApplication.shared.applicationState == .active }
			// Wait until we're back in Quill, then check.
			guard active else { continue }
			if isTunnelUp() {
				HeartbeatManager.shared.start(true)
				try await Task.sleep(nanoseconds: 1_000_000_000)
				return
			}
		}
		throw VPNError.timedOut
	}
}
