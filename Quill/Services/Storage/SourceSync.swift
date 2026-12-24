import Foundation
import Security
import CryptoKit
import CoreData

/// Keeps the list of sources the same on every device through iCloud Keychain,
/// the same way certificates sync (see CertificateSync).
///
/// Each source is one small synchronizable keychain item. Removing a source leaves a
/// "removed" marker, so other devices drop it too instead of adding it back.
@MainActor
enum SourceSync {
	nonisolated static let enabledKey = "Quill.iCloudSourceSync"
	private nonisolated static let _service = "Quill.SourceSync"
	private static let _lastSyncKey = "Quill.iCloudSourceSync.lastSync"
	private static var _isSyncing = false

	enum Outcome: Equatable {
		case synced(uploaded: Int, added: Int, removed: Int)
		case unavailable(String)
	}

	private struct _Payload: Codable, Sendable {
		var identifier: String
		var url: String?
		var name: String?
		var iconURL: String?
		/// Set on a "removed" marker.
		var removedAt: Date?
	}

	nonisolated static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
	static var lastSync: Date? { UserDefaults.standard.object(forKey: _lastSyncKey) as? Date }

	@discardableResult
	static func sync() async -> Outcome {
		guard isEnabled, !_isSyncing else { return .synced(uploaded: 0, added: 0, removed: 0) }
		_isSyncing = true
		defer { _isSyncing = false }

		let previousSync = lastSync
		var sources: [String: _Payload] = [:]
		var markers: [String: _Payload] = [:]
		for (account, payload) in _remoteItems() {
			if payload.removedAt != nil { markers[payload.identifier] = payload } else { sources[account] = payload }
		}

		var uploaded = 0
		var removedHere = 0
		var localIdentifiers = Set<String>()
		for source in Storage.shared.getSources() {
			guard let identifier = source.identifier, let url = source.sourceURL else { continue }
			// Removed on another device since this one last synced: remove it here too.
			// One added here after the removal was added back on purpose.
			if let marker = markers[identifier], let removedAt = marker.removedAt, let previousSync, removedAt > previousSync,
			   removedAt > (source.date ?? .distantPast) {
				Storage.shared.context.delete(source)
				removedHere += 1
				continue
			}
			localIdentifiers.insert(identifier)
			// It's here, so any older removal no longer applies.
			if markers[identifier] != nil { SecItemDelete(_query(account: _markerAccount(identifier)) as CFDictionary) }
			let account = _account(identifier)
			guard sources[account] == nil else { continue }
			let payload = _Payload(identifier: identifier, url: url.absoluteString, name: source.name, iconURL: source.iconURL?.absoluteString)
			switch _save(payload, account: account) {
			case errSecSuccess: uploaded += 1
			case errSecMissingEntitlement, errSecNotAvailable, errSecInteractionNotAllowed:
				return .unavailable(.localized("iCloud Keychain isn't available to Quill on this device. Make sure iCloud Keychain is on in Settings → your name → iCloud → Passwords and Keychain."))
			default: break
			}
		}
		if removedHere > 0 { Storage.shared.saveContext() }

		var added = 0
		for payload in sources.values where !localIdentifiers.contains(payload.identifier) {
			if let marker = markers[payload.identifier], marker.removedAt != nil { continue }
			guard let string = payload.url, let url = URL(string: string), url.scheme?.lowercased() == "https" || url.scheme?.lowercased() == "http" else { continue }
			var failed = false
			Storage.shared.addSource(url, name: payload.name ?? url.host, identifier: payload.identifier, iconURL: payload.iconURL.flatMap(URL.init(string:))) { error in
				failed = error != nil
			}
			if !failed { added += 1 }
		}

		UserDefaults.standard.set(Date(), forKey: _lastSyncKey)
		return .synced(uploaded: uploaded, added: added, removed: removedHere)
	}

	/// Call after a source is added on this device.
	nonisolated static func noteAdded() {
		guard isEnabled else { return }
		Task { @MainActor in await sync() }
	}

	/// Call when a source is removed on this device, so other devices remove it too.
	nonisolated static func noteRemoved(_ identifier: String?) {
		guard isEnabled, let identifier else { return }
		SecItemDelete(_query(account: _account(identifier)) as CFDictionary)
		let marker = _Payload(identifier: identifier, removedAt: Date())
		SecItemDelete(_query(account: _markerAccount(identifier)) as CFDictionary)
		_ = _save(marker, account: _markerAccount(identifier))
	}

	/// Removes every synced source from iCloud Keychain. Sources on this device stay.
	static func removeAllFromiCloud() {
		let query: [String: Any] = [
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: _service,
			kSecAttrSynchronizable as String: kCFBooleanTrue as Any,
			kSecUseDataProtectionKeychain as String: true
		]
		SecItemDelete(query as CFDictionary)
		UserDefaults.standard.removeObject(forKey: _lastSyncKey)
	}

	// MARK: Keychain

	private nonisolated static func _account(_ identifier: String) -> String {
		SHA256.hash(data: Data(identifier.utf8)).map { String(format: "%02x", $0) }.joined()
	}

	private nonisolated static func _markerAccount(_ identifier: String) -> String {
		"removed-" + _account(identifier)
	}

	private nonisolated static func _query(account: String) -> [String: Any] {
		[
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: _service,
			kSecAttrAccount as String: account,
			kSecAttrSynchronizable as String: kCFBooleanTrue as Any,
			kSecUseDataProtectionKeychain as String: true
		]
	}

	private nonisolated static func _save(_ payload: _Payload, account: String) -> OSStatus {
		guard let data = try? JSONEncoder().encode(payload) else { return errSecParam }
		var add = _query(account: account)
		add[kSecValueData as String] = data
		add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
		add[kSecAttrLabel as String] = "Quill source" + (payload.name.map { " (\($0))" } ?? "")
		return SecItemAdd(add as CFDictionary, nil)
	}

	private static func _remoteItems() -> [(String, _Payload)] {
		let query: [String: Any] = [
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: _service,
			kSecAttrSynchronizable as String: kCFBooleanTrue as Any,
			kSecUseDataProtectionKeychain as String: true,
			kSecMatchLimit as String: kSecMatchLimitAll,
			kSecReturnAttributes as String: true,
			kSecReturnData as String: true
		]
		var result: CFTypeRef?
		guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let items = result as? [[String: Any]] else { return [] }
		return items.compactMap { item in
			guard
				let account = item[kSecAttrAccount as String] as? String,
				let data = item[kSecValueData as String] as? Data,
				let payload = try? JSONDecoder().decode(_Payload.self, from: data)
			else { return nil }
			return (account, payload)
		}
	}
}
