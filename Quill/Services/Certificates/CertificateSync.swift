import Foundation
import Security
import UIKit

/// Keeps certificates the same on every device through iCloud Keychain.
///
/// Each certificate (its .p12, its profile and its password) is saved as one synchronizable keychain item.
/// iCloud Keychain copies it to the person's other devices, and Quill on those devices adds any it doesn't have yet.
/// Items are named by a hash of the .p12, so the same certificate is never added twice.
@MainActor
enum CertificateSync {
	nonisolated static let enabledKey = "Quill.iCloudCertificateSync"
	private nonisolated static let _keychain = SyncedKeychain<_Payload>(service: "Quill.CertificateSync", label: "Quill certificate")
	private static let _lastSyncKey = "Quill.iCloudCertificateSync.lastSync"
	private nonisolated static let _removedKey = "Quill.iCloudCertificateSync.removed"
	private static var _isSyncing = false

	enum Outcome: Equatable {
		case synced(uploaded: Int, added: Int)
		case unavailable(String)
	}

	nonisolated static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
	static var lastSync: Date? { UserDefaults.standard.object(forKey: _lastSyncKey) as? Date }

	private struct _Payload: Codable, Sendable {
		var p12: Data
		var provision: Data
		var password: String?
		var nickname: String?
		var date: Date?
	}

	/// Uploads local certificates and adds the ones other devices uploaded.
	@discardableResult
	static func sync() async -> Outcome {
		guard isEnabled, !_isSyncing else { return .synced(uploaded: 0, added: 0) }
		_isSyncing = true
		defer { _isSyncing = false }

		var removed = Set(UserDefaults.standard.stringArray(forKey: _removedKey) ?? [])
		var localHashes = Set<String>()
		var uploaded = 0

		for cert in _syncableCertificates() {
			guard
				let p12URL = Storage.shared.getFile(.certificate, from: cert),
				let provisionURL = Storage.shared.getFile(.provision, from: cert),
				let p12 = try? Data(contentsOf: p12URL),
				let provision = try? Data(contentsOf: provisionURL)
			else { continue }
			let hash = SyncedKeychainRules.account(for: p12)
			localHashes.insert(hash)
			// It's on this device, so if it was removed from iCloud before, it was imported again since.
			removed.remove(hash)
			let payload = _Payload(p12: p12, provision: provision, password: cert.password, nickname: cert.nickname, date: cert.date)
			let status = _keychain.add(payload, name: payload.nickname, account: hash)
			if status == errSecSuccess { uploaded += 1 }
			if let reason = SyncedKeychainRules.unavailableReason(status) { return .unavailable(reason) }
		}

		UserDefaults.standard.set(Array(removed), forKey: _removedKey)

		var added = 0
		for (account, payload) in _keychain.items() where !localHashes.contains(account) && !removed.contains(account) {
			// A certificate arriving from another device mustn't change which one signs.
			let selected = Storage.shared.selectedCertificate
			if await _add(payload) {
				added += 1
				Storage.shared.reselect(selected)
			}
		}

		UserDefaults.standard.set(Date(), forKey: _lastSyncKey)
		return .synced(uploaded: uploaded, added: added)
	}

	/// Call before a certificate's files are deleted, so other devices stop receiving it.
	nonisolated static func forget(_ cert: CertificatePair) {
		guard
			isEnabled,
			let url = Storage.shared.getFile(.certificate, from: cert),
			let p12 = try? Data(contentsOf: url)
		else { return }
		let hash = SyncedKeychainRules.account(for: p12)
		_keychain.remove(hash)
		var removed = UserDefaults.standard.stringArray(forKey: _removedKey) ?? []
		if !removed.contains(hash) { removed.append(hash) }
		UserDefaults.standard.set(removed, forKey: _removedKey)
	}

	/// Removes every synced certificate from iCloud Keychain. Certificates on this device stay.
	static func removeAllFromiCloud() {
		_keychain.removeAll()
		UserDefaults.standard.removeObject(forKey: _lastSyncKey)
	}

	// MARK: Certificates

	/// Apple ID certificates are made for one device, so they're never synced.
	private static func _syncableCertificates() -> [CertificatePair] {
		((try? Storage.shared.context.fetch(CertificatePair.fetchRequest())) ?? []).filter { !AppleIDAccount.isAppleID($0) }
	}

	private static func _add(_ payload: _Payload) async -> Bool {
		let folder = FileManager.default.temporaryDirectory.appendingPathComponent("CertificateSync-\(UUID().uuidString)", isDirectory: true)
		defer { try? FileManager.default.removeItem(at: folder) }
		do {
			try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
			let p12URL = folder.appendingPathComponent("certificate.p12")
			let provisionURL = folder.appendingPathComponent("profile.mobileprovision")
			try payload.p12.write(to: p12URL)
			try payload.provision.write(to: provisionURL)
			return await withCheckedContinuation { continuation in
				FR.handleCertificateFiles(
					p12URL: p12URL,
					provisionURL: provisionURL,
					p12Password: payload.password ?? "",
					certificateName: payload.nickname ?? ""
				) { error in
					continuation.resume(returning: error == nil)
				}
			}
		} catch {
			return false
		}
	}
}
