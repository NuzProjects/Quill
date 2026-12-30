import Foundation
import UIKit
import NimbleExtensions

struct AppleIDMarker: Codable {
	let appleID: String
	let teamID: String
	let teamName: String
	var name: String? = nil

	var displayName: String {
		if let name, !name.isEmpty { return name }
		let team = teamName.replacingOccurrences(of: "(Personal Team)", with: "").trimmingCharacters(in: .whitespaces)
		return team.isEmpty ? appleID : team
	}
}

private struct AppleIDRecord: Codable {
	var appleID: String
	var password: String
	var adsid: String?
	var token: String?
	var tokenExpiry: Date?
	var teamID: String
	var teamName: String
	var serialNumber: String
	var udid: String
	var anisette: AnisetteState?
}

enum AppleIDAccountError: LocalizedError {
	case missingAccount
	case certificateGone
	case deviceNotInProfile(udid: String, reason: String?)

	var errorDescription: String? {
		switch self {
		case .missingAccount: .localized("This Apple ID's sign-in details are missing. Delete it and sign in again in Settings → Certificates.")
		case .certificateGone: .localized("The certificate for this Apple ID was revoked, possibly by another signing tool. Delete it and sign in again to make a new one.")
		case .deviceNotInProfile(let udid, let reason):
			String(format: .localized("Apple's profile doesn't include this device (UDID %@), so the app wouldn't install."), udid)
				+ (reason.map { "\n\n" + $0 } ?? "")
		}
	}
}

enum AppleIDAccount {
	static let markerName = "appleid.json"
	static let appLifetimeDays = 7
	private static let keychainService = "Feather.AppleID"
	private static var _markerCache: [String: AppleIDMarker?] = [:]
	private static let _cacheLock = NSLock()

	static func marker(for cert: CertificatePair) -> AppleIDMarker? {
		guard let uuid = cert.uuid else { return nil }
		_cacheLock.lock()
		defer { _cacheLock.unlock() }
		if let cached = _markerCache[uuid] { return cached }
		let url = FileManager.default.certificates(uuid).appendingPathComponent(markerName)
		let marker = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(AppleIDMarker.self, from: $0) }
		_markerCache[uuid] = marker
		return marker
	}

	static func isAppleID(_ cert: CertificatePair) -> Bool {
		marker(for: cert) != nil
	}

	static func forget(uuid: String) {
		_cacheLock.lock()
		_markerCache[uuid] = nil
		_cacheLock.unlock()
		SecItemDelete([
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: keychainService,
			kSecAttrAccount as String: uuid
		] as CFDictionary)
	}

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

	private static func _load(_ uuid: String) -> AppleIDRecord? {
		var result: CFTypeRef?
		let status = SecItemCopyMatching([
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: keychainService,
			kSecAttrAccount as String: uuid,
			kSecReturnData as String: true
		] as CFDictionary, &result)
		guard status == errSecSuccess, let data = result as? Data else { return nil }
		return try? JSONDecoder().decode(AppleIDRecord.self, from: data)
	}

	private static func _save(_ record: AppleIDRecord, uuid: String) {
		guard let data = try? JSONEncoder().encode(record) else { return }
		let query: [String: Any] = [
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: keychainService,
			kSecAttrAccount as String: uuid
		]
		let update: [String: Any] = [kSecValueData as String: data]
		if SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecItemNotFound {
			var add = query
			add[kSecValueData as String] = data
			add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
			SecItemAdd(add as CFDictionary, nil)
		}
	}

	static func signIn(
		appleID: String,
		password: String,
		udid: String,
		code: @escaping VerificationCodeProvider,
		confirmRevoke: @escaping (Int) async -> Bool
	) async throws {
		let uuid = UUID().uuidString
		var anisetteState: AnisetteState?
		let anisette = AnisetteProvider(state: nil) { anisetteState = $0 }
		let lookup = GrandSlamLookup(anisette: anisette)
		let client = GrandSlamClient(lookup: lookup)

		let appleID = appleID.lowercased()
		let login = try await client.authenticate(username: appleID, password: password, code: code)
		let token = try await client.xcodeToken(for: login)
		let services = DeveloperServices(lookup: lookup, adsid: login.adsid, token: token.token)

		guard let team = try await services.teams().first else { throw DeveloperServicesError.noTeam }
		services.teamID = team.id

		let deviceName = await MainActor.run { UIDevice.current.name }
		try await services.registerDevice(udid: udid, name: deviceName)

		let keys = try SigningKeyPair()
		let request = try keys.certificateRequest(commonName: "Feather")
		let certificate: Data
		do {
			certificate = try await services.createCertificate(csr: request)
		} catch DeveloperServicesError.apple(let reason) {
			// Only offered when Apple refuses: a dropped connection must not lead to revoking certificates.
			let existing = try await services.certificates()
			guard !existing.isEmpty else { throw DeveloperServicesError.apple(reason) }
			guard await confirmRevoke(existing.count) else { throw GrandSlamError.cancelled }
			for item in existing {
				try await services.revokeCertificate(id: item.id)
			}
			certificate = try await services.createCertificate(csr: request)
		}

		let p12Password = UUID().uuidString
		let p12 = try keys.pkcs12(certificate: certificate, password: p12Password, name: "Feather (\(appleID))")
		guard let serial = SigningCertificateInfo.serialNumber(of: certificate) else { throw AppleIDCryptoError.failed("serial") }
		// The signing certificate itself is valid for a year, but the provisioning profile Apple hands out is what
		// actually limits an app (7 days on a free account). Start from the shorter window; each signing then
		// replaces it with the real profile expiry.
		let certificateExpiry = SigningCertificateInfo.expiration(of: certificate) ?? Date().addingTimeInterval(365 * 86400)
		let expiration = min(certificateExpiry, Date().addingTimeInterval(7 * 86400))

		let directory = FileManager.default.certificates(uuid)
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
		try p12.write(to: directory.appendingPathComponent("AppleID.p12"), options: .atomic)
		try JSONEncoder().encode(AppleIDMarker(appleID: appleID, teamID: team.id, teamName: team.name, name: login.name))
			.write(to: directory.appendingPathComponent(markerName), options: .atomic)

		_save(AppleIDRecord(
			appleID: appleID,
			password: password,
			adsid: login.adsid,
			token: token.token,
			tokenExpiry: token.expiry,
			teamID: team.id,
			teamName: team.name,
			serialNumber: serial,
			udid: udid,
			anisette: anisetteState ?? anisette.state
		), uuid: uuid)

		await MainActor.run {
			Storage.shared.addCertificate(uuid: uuid, password: p12Password, expiration: expiration) { _ in }
		}
	}

	struct Provisioned {
		let bundleIdentifier: String
		let profile: Data
	}

	private static func _authenticatedServices(for cert: CertificatePair) async throws -> (services: DeveloperServices, record: AppleIDRecord, uuid: String) {
		guard let uuid = cert.uuid, var record = _load(uuid) else { throw AppleIDAccountError.missingAccount }

		let anisette = AnisetteProvider(state: record.anisette) { state in
			record.anisette = state
			_save(record, uuid: uuid)
		}
		let lookup = GrandSlamLookup(anisette: anisette)

		let services: DeveloperServices
		if let adsid = record.adsid, let token = record.token, let expiry = record.tokenExpiry, expiry > Date().addingTimeInterval(300) {
			services = DeveloperServices(lookup: lookup, adsid: adsid, token: token, teamID: record.teamID)
		} else {
			let client = GrandSlamClient(lookup: lookup)
			let login = try await client.authenticate(username: record.appleID, password: record.password) { bySMS in
				await AppleIDCodePrompt.ask(appleID: record.appleID, bySMS: bySMS)
			}
			let token = try await client.xcodeToken(for: login)
			record.adsid = login.adsid
			record.token = token.token
			record.tokenExpiry = token.expiry
			record.anisette = anisette.state
			_save(record, uuid: uuid)
			services = DeveloperServices(lookup: lookup, adsid: login.adsid, token: token.token, teamID: record.teamID)
		}
		return (services, record, uuid)
	}

	static func listRegisteredBundleIDs(_ cert: CertificatePair) async throws -> [DeveloperBundleID] {
		let (services, _, _) = try await _authenticatedServices(for: cert)
		return try await services.listBundleIDs()
	}

	static func provision(_ cert: CertificatePair, bundleIdentifier original: String) async throws -> Provisioned {
		let (services, record, _) = try await _authenticatedServices(for: cert)
		return try await _provisionSingle(cert, services: services, record: record, bundleIdentifier: original, updateCertExpiry: true)
	}

	/// Provisions profiles for one or more kept extension bundle identifiers in a single authenticated session.
	static func provisionExtensions(_ cert: CertificatePair, bundleIdentifiers: [String]) async throws -> [String: Provisioned] {
		guard !bundleIdentifiers.isEmpty else { return [:] }
		let (services, record, _) = try await _authenticatedServices(for: cert)
		var results: [String: Provisioned] = [:]
		for extID in bundleIdentifiers {
			let provisioned = try await _provisionSingle(cert, services: services, record: record, bundleIdentifier: extID, updateCertExpiry: false)
			results[extID] = provisioned
		}
		return results
	}

	private static func _provisionSingle(
		_ cert: CertificatePair,
		services: DeveloperServices,
		record: AppleIDRecord,
		bundleIdentifier original: String,
		updateCertExpiry: Bool
	) async throws -> Provisioned {
		let suffix = "." + record.teamID
		let identifier = original.hasSuffix(suffix) ? original : original + suffix
		let name = "Feather " + identifier.map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined()

		let deviceName = await MainActor.run { UIDevice.current.name }
		// The UDID saved at sign-in is only a fallback: this device may not be the one that signed in.
		let udid = knownUDID?.value ?? record.udid
		// Not fatal by itself: the device may already be registered. The profile below shows whether it is.
		var registrationProblem: String?
		do {
			try await services.registerDevice(udid: udid, name: deviceName)
		} catch {
			registrationProblem = error.localizedDescription
		}
		let (bundleID, created) = try await services.bundleID(identifier, name: String(name.prefix(60)))
		AppIDUsage.record(identifier, teamID: record.teamID, created: created)
		guard let certificate = try await services.certificates().first(where: { $0.serialNumber == record.serialNumber }) else {
			await MainActor.run {
				cert.revoked = true
				Storage.shared.saveContext()
			}
			throw AppleIDAccountError.certificateGone
		}
		let devices = try await services.deviceIDs()
		let profile = try await services.profile(bundleID: bundleID, certificateID: certificate.id, deviceIDs: devices)
		if let devices = profilePropertyList(profile)?["ProvisionedDevices"] as? [String],
			!devices.contains(where: { $0.uppercased() == udid.uppercased() }) {
			throw AppleIDAccountError.deviceNotInProfile(udid: udid, reason: registrationProblem)
		}
		if updateCertExpiry, let profileExpiry = profileExpiration(of: profile) {
			await MainActor.run {
				cert.expiration = profileExpiry
				Storage.shared.saveContext()
				CertificateExpiry.refresh()
			}
		}
		return Provisioned(bundleIdentifier: identifier, profile: profile)
	}
}

/// The ExpirationDate inside a provisioning profile (a signed plist), which is when apps signed with it stop launching.
func profileExpiration(of profile: Data) -> Date? {
	profilePropertyList(profile)?["ExpirationDate"] as? Date
}

private func profilePropertyList(_ profile: Data) -> [String: Any]? {
	guard
		let start = profile.range(of: Data("<?xml".utf8)),
		let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex),
		let plist = try? PropertyListSerialization.propertyList(from: profile[start.lowerBound..<end.upperBound], options: [], format: nil) as? [String: Any]
	else { return nil }
	return plist
}

/// Free Apple IDs can register 10 new App IDs per rolling 7 days. Quill can't ask Apple
/// how many are left, so it counts the ones it registered itself.
enum AppIDUsage {
	static let weeklyLimit = 10
	private static func _key(_ teamID: String) -> String { "Quill.appIDUsage.\(teamID)" }

	static func record(_ identifier: String, teamID: String, created: Bool) {
		var log = _log(teamID)
		if created { log[identifier] = Date().timeIntervalSince1970 }
		else if log[identifier] == nil { log[identifier] = 0 }
		UserDefaults.standard.set(log, forKey: _key(teamID))
	}

	/// Whether this identifier is already registered, so signing it again costs nothing.
	static func isKnown(_ identifier: String, teamID: String) -> Bool { _log(teamID)[identifier] != nil }

	/// App IDs created in the last 7 days, oldest first.
	static func recent(teamID: String) -> [Date] {
		let cutoff = Date().addingTimeInterval(-7 * 86400).timeIntervalSince1970
		return _log(teamID).values.filter { $0 > cutoff }.sorted().map { Date(timeIntervalSince1970: $0) }
	}

	/// When the oldest App ID from the last 7 days stops counting against the limit.
	static func nextSlot(teamID: String) -> Date? { recent(teamID: teamID).first?.addingTimeInterval(7 * 86400) }

	private static func _log(_ teamID: String) -> [String: Double] {
		UserDefaults.standard.dictionary(forKey: _key(teamID)) as? [String: Double] ?? [:]
	}
}

enum AppleIDCodePrompt {
	@MainActor
	static func ask(appleID: String, bySMS: Bool) async -> String? {
		// Nobody can type a code while Quill refreshes apps in the background.
		guard UIApplication.shared.applicationState != .background else { return nil }
		return await withCheckedContinuation { continuation in
			let alert = UIAlertController(
				title: .localized("Verification Code"),
				message: bySMS
					? String(format: .localized("Enter the code Apple texted to the phone number for %@."), appleID)
					: String(format: .localized("Enter the code shown on your other Apple devices for %@."), appleID),
				preferredStyle: .alert
			)
			alert.addTextField {
				$0.keyboardType = .numberPad
				$0.textContentType = .oneTimeCode
				$0.placeholder = "123456"
			}
			alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel) { _ in
				continuation.resume(returning: nil)
			})
			alert.addAction(UIAlertAction(title: .localized("Continue"), style: .default) { _ in
				let text = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
				continuation.resume(returning: text.isEmpty ? nil : text)
			})
			guard let presenter = UIApplication.topViewController() else {
				continuation.resume(returning: nil)
				return
			}
			presenter.present(alert, animated: true)
		}
	}
}
