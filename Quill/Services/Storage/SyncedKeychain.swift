import CryptoKit
import Foundation
import Security

/// Items that iCloud Keychain copies to the person's other devices, each one a small JSON payload.
struct SyncedKeychain<Payload: Codable>: Sendable {
	/// The keychain service. It must never change, or what's already synced is lost.
	let service: String
	/// What Keychain calls each item, before its name.
	let label: String

	private var _service: [String: Any] {
		[
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: service,
			kSecAttrSynchronizable as String: kCFBooleanTrue as Any,
			kSecUseDataProtectionKeychain as String: true
		]
	}

	private func _item(_ account: String) -> [String: Any] {
		_service.merging([kSecAttrAccount as String: account]) { _, new in new }
	}

	func add(_ payload: Payload, name: String?, account: String) -> OSStatus {
		guard let data = try? JSONEncoder().encode(payload) else { return errSecParam }
		var item = _item(account)
		item[kSecValueData as String] = data
		item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
		item[kSecAttrLabel as String] = label + (name.map { " (\($0))" } ?? "")
		return SecItemAdd(item as CFDictionary, nil)
	}

	func items() -> [(account: String, payload: Payload)] {
		var query = _service
		query[kSecMatchLimit as String] = kSecMatchLimitAll
		query[kSecReturnAttributes as String] = true
		query[kSecReturnData as String] = true
		var result: CFTypeRef?
		guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let items = result as? [[String: Any]] else { return [] }
		return items.compactMap { item in
			guard
				let account = item[kSecAttrAccount as String] as? String,
				let data = item[kSecValueData as String] as? Data,
				let payload = try? JSONDecoder().decode(Payload.self, from: data)
			else { return nil }
			return (account, payload)
		}
	}

	func remove(_ account: String) {
		SecItemDelete(_item(account) as CFDictionary)
	}

	func removeAll() {
		SecItemDelete(_service as CFDictionary)
	}
}

/// The parts of iCloud Keychain sync that don't depend on what's synced.
enum SyncedKeychainRules {
	/// Accounts are named by a hash, so the same thing gets the same name on every device.
	static func account(for data: Data) -> String {
		SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
	}

	/// Why nothing can sync at all, or nil when `status` is only about one item.
	static func unavailableReason(_ status: OSStatus) -> String? {
		switch status {
		case errSecMissingEntitlement, errSecNotAvailable, errSecInteractionNotAllowed:
			return .localized("iCloud Keychain isn't available to Quill on this device. Make sure iCloud Keychain is on in Settings → your name → iCloud → Passwords and Keychain.")
		default:
			return nil
		}
	}
}
