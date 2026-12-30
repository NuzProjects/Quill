import UIKit
import IDeviceSwift

/// Makes sure a loopback tunnel is up before an idevice install: WireGuard answered by
/// `LoopbackVPN`, or LocalDevVPN.
///
/// iOS doesn't let one app switch on another app's VPN, so Quill can't connect it silently.
/// What it can do is ask LocalDevVPN to connect through its `enable` link, which brings
/// LocalDevVPN forward, connects, and sends you back to Quill. Quill then carries on with the install.
enum VPNConnector {
	static let enabledKey = "Feather.autoConnectVPN"

	enum VPNError: LocalizedError {
		case notInstalled
		case timedOut
		case wireGuardDown

		var errorDescription: String? {
			switch self {
			case .notInstalled:
				return String.localized("LocalDevVPN isn't installed, so Quill couldn't connect it. Install LocalDevVPN, connect it, then try again.")
			case .timedOut:
				return String.localized("LocalDevVPN didn't connect in time. Open LocalDevVPN, tap Connect, then come back and try again.")
			case .wireGuardDown:
				return String.localized("Quill couldn't reach your device. Turn on the Quill tunnel in WireGuard while on Wi-Fi, then try again. To set it up, go to Settings → Installation Method → WireGuard.")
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

	/// True when a loopback VPN is switched on. Unlike `isTunnelUp`, it doesn't need the device
	/// to answer.
	static func isVPNOn() -> Bool {
		var list: UnsafeMutablePointer<ifaddrs>?
		guard getifaddrs(&list) == 0, let list else { return false }
		defer { freeifaddrs(list) }
		return sequence(first: list, next: { $0.pointee.ifa_next }).contains { pointer in
			let entry = pointer.pointee
			guard
				entry.ifa_flags & UInt32(IFF_UP) != 0,
				let address = entry.ifa_addr,
				address.pointee.sa_family == sa_family_t(AF_INET)
			else { return false }
			var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
			guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { return false }
			return SetupRules.isLoopbackVPN(interface: String(cString: entry.ifa_name), address: String(cString: host))
		}
	}

	/// Does nothing when neither WireGuard nor Auto-VPN Connection is on, or the tunnel is already up.
	/// With WireGuard it waits for the tunnel; with Auto-VPN it opens LocalDevVPN and waits
	/// (up to `timeout` seconds).
	static func ensureConnected(timeout: TimeInterval = 30) async throws {
		// IDeviceKit leaves this set when a tunnel fails (the VPN was off, say), and then every
		// later install fails too until Quill is reopened.
		if HeartbeatManager.shared.isRsd { HeartbeatManager.shared.isRestartInProgress = false }

		let usesWireGuard = LoopbackVPN.isEnabled
		if usesWireGuard { LoopbackVPN.shared.startIfEnabled() }
		guard usesWireGuard || isEnabled else { return }
		if await Task.detached(priority: .userInitiated, operation: { isTunnelUp() }).value { return }

		if usesWireGuard {
			let canAsk = await MainActor.run { isEnabled && isLocalDevVPNInstalled }
			if !canAsk {
				// After Quill restarts, WireGuard takes a few seconds to notice and handshake again.
				let deadline = Date().addingTimeInterval(min(timeout, 20))
				while Date() < deadline {
					try await Task.sleep(nanoseconds: 1_000_000_000)
					if await Task.detached(priority: .userInitiated, operation: { isTunnelUp() }).value {
						HeartbeatManager.shared.start(true)
						try await Task.sleep(nanoseconds: 1_000_000_000)
						return
					}
				}
				throw VPNError.wireGuardDown
			}
		}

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
			if await Task.detached(priority: .userInitiated, operation: { isTunnelUp() }).value {
				HeartbeatManager.shared.start(true)
				try await Task.sleep(nanoseconds: 1_000_000_000)
				return
			}
		}
		throw VPNError.timedOut
	}
}
