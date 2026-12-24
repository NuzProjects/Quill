import Foundation
import Security

/// Tells whether Quill is still on the device its saved data was made on.
///
/// A backup restore or a new phone brings back Quill's settings, including the UDID it
/// remembered, but not Keychain items marked "this device only". Quill leaves one of those as a
/// marker. If the marker is gone while Quill remembers having made one, this is a different device
/// and everything remembered about the old one is dropped instead of being trusted.
enum DeviceIdentity {
	static let changedNotification = Notification.Name("Quill.DeviceIdentity.changed")

	private static let keychainService = "Quill.DeviceMarker"
	private static let keychainAccount = "marker"
	private static let seenKey = "Quill.device.markerSeen"

	/// Run once at launch, before anything reads the saved UDID.
	@discardableResult
	static func reconcile() -> Bool {
		let defaults = UserDefaults.standard
		if hasMarker() {
			defaults.set(true, forKey: seenKey)
			return false
		}

		let movedDevice = defaults.bool(forKey: seenKey)
		// Quill from before the marker existed can't say which device its data came from, so only the
		// UDID found through Safari (cheap to find again) is dropped. A pairing file's UDID is kept.
		AppleIDAccount.forgetDeviceUDID(includingPairingFile: movedDevice)
		createMarker()
		defaults.set(true, forKey: seenKey)

		if movedDevice {
			DevLog.shared.log(.warning, "Quill is on a different device than before, so the remembered UDID was dropped", category: "Device")
			NotificationCenter.default.post(name: changedNotification, object: nil)
			return true
		}
		return false
	}

	/// The marker's random value, which tells a backup made on this device from another's.
	static var marker: String? {
		var result: CFTypeRef?
		let status = SecItemCopyMatching([
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: keychainService,
			kSecAttrAccount as String: keychainAccount,
			kSecReturnData as String: true
		] as CFDictionary, &result)
		guard status == errSecSuccess, let data = result as? Data else { return nil }
		return String(data: data, encoding: .utf8)
	}

	private static func hasMarker() -> Bool {
		SecItemCopyMatching([
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: keychainService,
			kSecAttrAccount as String: keychainAccount,
			kSecReturnData as String: false
		] as CFDictionary, nil) == errSecSuccess
	}

	private static func createMarker() {
		SecItemAdd([
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: keychainService,
			kSecAttrAccount as String: keychainAccount,
			kSecValueData as String: Data(UUID().uuidString.utf8),
			kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
		] as CFDictionary, nil)
	}
}
