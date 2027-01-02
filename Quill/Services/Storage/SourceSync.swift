import Foundation
import Security
import CoreData

/// Keeps the list of sources the same on every device through iCloud Keychain,
/// the same way certificates sync (see CertificateSync).
///
/// Each source is one small synchronizable keychain item. Removing a source leaves a
/// "removed" marker, so other devices drop it too instead of adding it back.
@MainActor
enum SourceSync {
	nonisolated static let enabledKey = "Quill.iCloudSourceSync"
	private nonisolated static let _keychain = SyncedKeychain<_Payload>(service: "Quill.SourceSync", label: "Quill source")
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
		for (account, payload) in _keychain.items() {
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
			if markers[identifier] != nil { _keychain.remove(_markerAccount(identifier)) }
			let account = _account(identifier)
			guard sources[account] == nil else { continue }
			let payload = _Payload(identifier: identifier, url: url.absoluteString, name: source.name, iconURL: source.iconURL?.absoluteString)
			let status = _keychain.add(payload, name: payload.name, account: account)
			if status == errSecSuccess { uploaded += 1 }
			if let reason = SyncedKeychainRules.unavailableReason(status) { return .unavailable(reason) }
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
		_keychain.remove(_account(identifier))
		let marker = _Payload(identifier: identifier, removedAt: Date())
		_keychain.remove(_markerAccount(identifier))
		_ = _keychain.add(marker, name: nil, account: _markerAccount(identifier))
	}

	/// Removes every synced source from iCloud Keychain. Sources on this device stay.
	static func removeAllFromiCloud() {
		_keychain.removeAll()
		UserDefaults.standard.removeObject(forKey: _lastSyncKey)
	}

	private nonisolated static func _account(_ identifier: String) -> String {
		SyncedKeychainRules.account(for: Data(identifier.utf8))
	}

	private nonisolated static func _markerAccount(_ identifier: String) -> String {
		"removed-" + _account(identifier)
	}
}
