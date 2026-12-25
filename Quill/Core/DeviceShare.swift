import Foundation

/// The rules and the web page for installing a signed app on a second device.
enum DeviceShare {
	/// Which devices a provisioning profile lets an app install on.
	enum Coverage: Equatable {
		case anyDevice
		/// Only the devices named in the profile, of which there are this many.
		case listed(Int)
		/// The profile names no devices and doesn't cover all of them, like an App Store one.
		case noDevices
		/// There is no profile to read.
		case unknown
	}

	static func coverage(hasProfile: Bool, provisionsAllDevices: Bool?, devices: [String]?) -> Coverage {
		guard hasProfile else { return .unknown }
		if provisionsAllDevices == true { return .anyDevice }
		guard let devices, !devices.isEmpty else { return .noDevices }
		return .listed(devices.count)
	}

	/// The page the QR code opens on the other device. iOS wants a tap before it shows the install prompt.
	static func page(appName: String, installLink: String) -> String {
		let name = escape(appName)
		return """
		<!DOCTYPE html>
		<html lang="en">
		<head>
		<meta charset="utf-8">
		<meta name="viewport" content="width=device-width, initial-scale=1">
		<title>Install \(name)</title>
		<style>
		:root { color-scheme: light dark; }
		body { font: 17px -apple-system, sans-serif; text-align: center; margin: 0; padding: 72px 28px; }
		h1 { font-size: 26px; overflow-wrap: anywhere; }
		a { display: inline-block; margin: 20px 0; padding: 14px 44px; border-radius: 999px; background: #5B85F0; color: #fff; font-weight: 600; text-decoration: none; }
		p { opacity: .65; line-height: 1.45; }
		</style>
		</head>
		<body>
		<h1>\(name)</h1>
		<a href="\(escape(installLink))">Install</a>
		<p>Tap Install, then Install again. The app appears on your Home Screen. Keep Quill open on the other device until it has finished downloading.</p>
		<p>If iOS says the app can't be installed, this device isn't covered by the certificate it was signed with.</p>
		</body>
		</html>
		"""
	}

	static func escape(_ text: String) -> String {
		text.replacingOccurrences(of: "&", with: "&amp;")
			.replacingOccurrences(of: "<", with: "&lt;")
			.replacingOccurrences(of: ">", with: "&gt;")
			.replacingOccurrences(of: "\"", with: "&quot;")
	}
}
