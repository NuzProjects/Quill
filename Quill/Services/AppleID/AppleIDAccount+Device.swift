import Foundation
import IDeviceSwift

/// This device's UDID, which Apple needs to sign for it.
extension AppleIDAccount {
	enum UDIDSource {
		case pairing
		case profile
	}

	static let detectedUDIDNotification = Notification.Name("Quill.AppleID.detectedUDID")

	static let udidProfileURL = URL(string: "https://quill.madebynuz.dev/udid")!

	private static let detectedUDIDKey = "AppleID.detectedUDID"

	private static let stalePairingUDIDKey = "AppleID.stalePairingUDID"

	static var knownUDID: (value: String, source: UDIDSource)? {
		if let udid = pairingFileUDID() { return (udid, .pairing) }
		if let udid = UserDefaults.standard.string(forKey: detectedUDIDKey), isValidUDID(udid) { return (udid, .profile) }
		return nil
	}

	static func isValidUDID(_ value: String) -> Bool {
		value.range(of: "^[0-9A-Fa-f-]{24,40}$", options: .regularExpression) != nil
	}

	private static let udidRequestedKey = "AppleID.udidRequested"

	/// Call when Quill opens the UDID page, so the link that comes back is expected.
	static func expectDetectedUDID() {
		UserDefaults.standard.set(Date(), forKey: udidRequestedKey)
	}

	/// A UDID Quill didn't ask for is confirmed before it's used.
	@MainActor
	static func receiveDetectedUDID(_ value: String) {
		let udid = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
		guard isValidUDID(udid), udid != knownUDID?.value.uppercased() else {
			if isValidUDID(udid) { _saveDetectedUDID(udid) }
			return
		}
		if let asked = UserDefaults.standard.object(forKey: udidRequestedKey) as? Date, Date().timeIntervalSince(asked) < 15 * 60 {
			_saveDetectedUDID(udid)
			return
		}
		UIAlertController.showAlertWithCancel(
			title: .localized("Use This UDID?"),
			message: String(format: .localized("A link wants Quill to use %@ as this device's UDID. Only continue if you just looked it up yourself."), udid),
			actions: [UIAlertAction(title: .localized("Use"), style: .default) { _ in _saveDetectedUDID(udid) }]
		)
	}

	private static func _saveDetectedUDID(_ udid: String) {
		UserDefaults.standard.set(udid, forKey: detectedUDIDKey)
		NotificationCenter.default.post(name: detectedUDIDNotification, object: udid)
	}

	/// The UDID this device gave while pairing. The pairing file made that way doesn't carry one.
	static func rememberPairedUDID(_ udid: String) {
		guard isValidUDID(udid) else { return }
		_saveDetectedUDID(udid)
	}

	/// Forgets the UDIDs remembered for a previous device. A pairing file's UDID is only set aside when
	/// asked, and a new pairing file for this device has a different UDID so it is picked up as normal.
	static func forgetDeviceUDID(includingPairingFile: Bool) {
		UserDefaults.standard.removeObject(forKey: detectedUDIDKey)
		if includingPairingFile, let udid = pairingFileUDID() {
			UserDefaults.standard.set(udid, forKey: stalePairingUDIDKey)
		}
	}

	static func pairingFileUDID() -> String? {
		let url = URL.documentsDirectory.appendingPathComponent("pairingFile.plist")
		guard
			let data = try? Data(contentsOf: url),
			let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
			let udid = plist["UDID"] as? String,
			!udid.isEmpty,
			udid != UserDefaults.standard.string(forKey: stalePairingUDIDKey)
		else { return nil }
		return udid
	}
}
