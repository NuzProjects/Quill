import Foundation

/// The short list shown after the first install that fails on this device, and never again.
enum FirstInstallChecklist {
	static let shownKey = "Quill.didShowInstallChecklist"

	/// True the first time it's called, then false for good.
	static func claim(in defaults: UserDefaults = .standard) -> Bool {
		guard !defaults.bool(forKey: shownKey) else { return false }
		defaults.set(true, forKey: shownKey)
		return true
	}

	static var title: String { NSLocalizedString("Before You Try Again", comment: "") }

	/// `usesDeviceVPN` is true for the idevice install method, which needs a loopback VPN.
	static func message(usesDeviceVPN: Bool) -> String {
		let vpn = usesDeviceVPN
			? NSLocalizedString("VPN: connect WireGuard or LocalDevVPN and make sure it's on.", comment: "")
			: NSLocalizedString("VPN: turn off other VPNs, DNS apps and content blockers.", comment: "")
		let certificate = NSLocalizedString("Certificate: in Settings → Certificates, check that the one you sign with isn't expired or revoked.", comment: "")
		let developerMode = NSLocalizedString("Developer Mode: on iOS 16 or later, turn it on in the iPhone's Settings → Privacy & Security → Developer Mode.", comment: "")
		return [vpn, certificate, developerMode].map { "• " + $0 }.joined(separator: "\n\n")
	}
}
