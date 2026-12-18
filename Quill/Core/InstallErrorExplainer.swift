import Foundation

/// Turns the raw errors iOS and the install tools give back into a plain explanation and a fix.
/// The raw text stays available for bug reports; this only decides what the person reads first.
enum InstallErrorExplainer {
	struct Explanation: Equatable {
		let title: String
		let message: String
	}

	/// Pulls a readable message out of any error, including the install tools'
	/// errors that don't adopt LocalizedError and only print as "SomeError(_message: ...)".
	static func rawMessage(for error: Error) -> String {
		if let localized = (error as? LocalizedError)?.errorDescription, !localized.isEmpty { return localized }
		var message: String?
		var code: String?
		for child in Mirror(reflecting: error).children {
			let label = child.label?.lowercased() ?? ""
			if label.contains("message"), let text = child.value as? String, !text.isEmpty { message = text }
			if label.contains("code") { code = "\(child.value)" }
		}
		if let message { return code.map { "\(message) (\($0))" } ?? message }
		return String(describing: error)
	}

	/// Nil when the error isn't one we recognise; show the raw message then.
	static func explain(_ raw: String) -> Explanation? {
		let text = raw.lowercased()
		func has(_ needles: String...) -> Bool { needles.contains { text.contains($0.lowercased()) } }

		if has("MismatchedApplicationIdentifierEntitlement", "MismatchedApplicationIdentifier", "ApplicationIdentifierEntitlement") {
			return .init(
				title: NSLocalizedString("Already Installed From Another Certificate", comment: ""),
				message: NSLocalizedString("A copy of this app signed with a different certificate is already on your device, and iOS won't replace it. Delete the installed app first, or sign this one with a different bundle ID.", comment: "")
			)
		}
		if has("revoked", "CertificateRevoked", "0xe8008018") {
			return .init(
				title: NSLocalizedString("Certificate Revoked", comment: ""),
				message: NSLocalizedString("Apple revoked the certificate this app was signed with, so iOS won't install it. Add a working certificate in Settings → Certificates and re-sign the app.", comment: "")
			)
		}
		if has("integrity could not be verified", "integrity") {
			let message = (AppleIDAccount.knownUDID == nil)
				? NSLocalizedString("iOS couldn't verify the app's signature. The most common cause is that this device isn't in the certificate's provisioning profile, which happens after switching phones. Find this device's UDID from the certificate's page, add it to the profile, then import the certificate again and re-sign.", comment: "")
				: NSLocalizedString("iOS couldn't verify the app's signature. Check that this device's UDID is in the certificate's provisioning profile, and that the certificate hasn't been revoked, then re-sign the app.", comment: "")
			return .init(title: NSLocalizedString("iOS Couldn't Verify the App", comment: ""), message: message)
		}
		if has("ApplicationVerificationFailed", "0xe8008015", "0xe8008016", "0xe800801c", "A valid provisioning profile for this executable was not found", "no valid provisioning profile", "provisioning profile") {
			return .init(
				title: NSLocalizedString("iOS Couldn't Verify the App", comment: ""),
				message: NSLocalizedString("iOS rejected the app's signature. This usually means the certificate was revoked or expired, or this device's UDID isn't in its provisioning profile. Check the certificate in Settings → Certificates, then re-sign and try again.", comment: "")
			)
		}
		if has("DeviceOSVersionTooLow", "MinimumOSVersion", "requires a newer version of iOS", "OSVersionTooLow") {
			return .init(
				title: NSLocalizedString("Needs a Newer iOS", comment: ""),
				message: NSLocalizedString("This app needs a newer version of iOS than this device has. Update iOS, or find an older version of the app.", comment: "")
			)
		}
		if has("DeviceFamilyNotSupported", "UIDeviceFamily", "IncorrectArchitecture", "BadArchitecture", "architecture") {
			return .init(
				title: NSLocalizedString("Not Made for This Device", comment: ""),
				message: NSLocalizedString("This app wasn't built for this kind of device, for example an iPad-only app on an iPhone. Look for a version made for your device.", comment: "")
			)
		}
		if has("InsufficientStorage", "ENOSPC", "No space left", "not enough space", "DiskFull") {
			return .init(
				title: NSLocalizedString("Not Enough Storage", comment: ""),
				message: NSLocalizedString("Your device doesn't have enough free space to install this app. Free up some space in Settings → General → iPhone Storage, then try again.", comment: "")
			)
		}
		if has("PackageInspectionFailed", "PackageExtractionFailed", "ExecutableTwiddleFailed", "InvalidIPA", "BundleInfoPlist", "MissingBundleExecutable", "corrupt", "damaged") {
			return .init(
				title: NSLocalizedString("The App File Is Damaged", comment: ""),
				message: NSLocalizedString("iOS couldn't read the app inside this file. Download the IPA again, or try a different copy.", comment: "")
			)
		}
		if has("Missing Pairing", "pairing file", "PairingDialogResponsePending", "InvalidHostID") {
			return .init(
				title: NSLocalizedString("Pairing File Needed", comment: ""),
				message: NSLocalizedString("The idevice install method needs a pairing file. Import one in Settings → Installation, or switch Installation Type back to Server.", comment: "")
			)
		}
		if has("RSD adapter", "RSD handshake", "TCP provider", "Cannot connect to AFC", "Error writing to AFC", "connection refused", "Connection reset", "timed out", "heartbeat") {
			return .init(
				title: NSLocalizedString("Couldn't Reach the Installer", comment: ""),
				message: NSLocalizedString("Quill couldn't talk to your device's installer. Make sure LocalDevVPN is connected, then restart the heartbeat in Settings → Installation and try again.", comment: "")
			)
		}
		if has("NIOCore.IOError", "NIOPosix", "IOError", "Broken pipe", "EPIPE", "Socket is not connected") {
			return .init(
				title: NSLocalizedString("iOS Stopped Downloading the App", comment: ""),
				message: NSLocalizedString("iOS closed the connection while Quill was sending it the app, which usually means iOS refused the app partway through. Common causes are extensions or entitlements the certificate doesn't cover. Open the app in Signing, check App Extensions, and remove the ones you don't need, or sign with a wildcard certificate. Switching the Server Type in Settings → Installation can also help.", comment: "")
			)
		}
		if has("AppBlacklisted", "denied by policy") {
			return .init(
				title: NSLocalizedString("iOS Blocked This App", comment: ""),
				message: NSLocalizedString("iOS refused to install this app on this device. If it's an app iOS blocks, signing it again won't help.", comment: "")
			)
		}
		return nil
	}

	/// What to show the person: the explanation if there is one, with the raw text underneath for reports.
	static func display(for error: Error, fallbackTitle: String) -> Explanation {
		let raw = rawMessage(for: error)
		guard let explanation = explain(raw) else { return .init(title: fallbackTitle, message: raw) }
		guard explanation.message != raw else { return explanation }
		return .init(title: explanation.title, message: explanation.message + "\n\n" + String(format: NSLocalizedString("Details: %@", comment: ""), raw))
	}
}
