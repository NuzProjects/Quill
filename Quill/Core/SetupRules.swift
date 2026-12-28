import Foundation

/// What the Setup checklist shows: each step, whether it's done, and whether installing needs it.
enum SetupRules {
	enum Kind: CaseIterable {
		case certificate, pairing, vpn, notifications
	}

	struct State {
		/// Nil when no certificate is selected.
		var certificate: CertificateHealth?
		/// The idevice install method, which can't install without pairing and a VPN.
		var usesIdevice = false
		/// JIT and My iPhone use pairing and the VPN too (iOS 17.4 or later).
		var supportsDeviceTools = true
		var isPaired = false
		/// A loopback VPN is switched on, whether or not the device answers through it.
		var isVPNOn = false
		/// Quill can reach the device through it. That can fail on cellular.
		var isDeviceReachable = false
		var notificationsAllowed = false
	}

	struct Step: Equatable {
		let kind: Kind
		let isDone: Bool
		let isRequired: Bool
	}

	static func steps(for state: State) -> [Step] {
		var steps = [Step(
			kind: .certificate,
			isDone: state.certificate == .good || state.certificate == .expiringSoon,
			isRequired: true
		)]
		if state.usesIdevice || state.supportsDeviceTools {
			steps.append(Step(kind: .pairing, isDone: state.isPaired, isRequired: state.usesIdevice))
			steps.append(Step(kind: .vpn, isDone: state.isVPNOn || state.isDeviceReachable, isRequired: state.usesIdevice))
		}
		steps.append(Step(kind: .notifications, isDone: state.notificationsAllowed, isRequired: false))
		return steps
	}

	/// Whether a network interface belongs to a loopback VPN. WireGuard's Quill tunnel and
	/// LocalDevVPN both give this device an address in 10.7.0.x.
	static func isLoopbackVPN(interface: String, address: String) -> Bool {
		interface.hasPrefix("utun") && address.hasPrefix("10.7.0.")
	}

	/// How many required steps are still to do.
	static func remaining(in steps: [Step]) -> Int {
		steps.filter { $0.isRequired && !$0.isDone }.count
	}
}
