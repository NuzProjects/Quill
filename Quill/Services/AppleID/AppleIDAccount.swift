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
