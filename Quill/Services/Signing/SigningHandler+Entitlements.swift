import Foundation
import ZsignC
import OSLog

/// What the signed app is allowed to do.
extension SigningHandler {
	/// The provisioning profile this app will be signed with.
	private func _profile() async -> Certificate? {
		if let _provisionOverride { return CertificateReader(_provisionOverride).decoded }
		let certificate = appCertificate
		let file = await MainActor.run { certificate.flatMap { Storage.shared.getFile(.provision, from: $0) } }
		return file.flatMap { CertificateReader($0).decoded }
	}

	/// The entitlements file picked by the person or written by an earlier step.
	private func _chosenEntitlements() -> [String: Any]? {
		guard let file = _options.appEntitlementsFile, let data = try? Data(contentsOf: file) else { return nil }
		return (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any]
	}

	private func _useEntitlements(_ entitlements: [String: Any]) throws {
		let data = try PropertyListSerialization.data(fromPropertyList: entitlements, format: .xml, options: 0)
		let url = _uniqueWorkDir.appendingPathComponent(UUID().uuidString).appendingPathExtension("plist")
		try data.write(to: url, options: .atomic)
		_options.appEntitlementsFile = url
	}

	/// Provisions individual mobileprovision profiles for extensions the user chose to keep on a free Apple ID.
	func _provisionKeptExtensions(for app: URL, certificate: CertificatePair) async throws {
		let kept = Set(_options.keptExtensions)
		let present = AppCompatibility.appExtensions(in: app).filter { kept.contains($0) }
		guard !present.isEmpty else { return }

		var pathByIdentifier: [String: URL] = [:]
		for path in present {
			let extURL = app.appendingPathComponent(path)
			let plistURL = extURL.appendingPathComponent("Info.plist")
			guard let dict = NSDictionary(contentsOf: plistURL) as? [String: Any],
			      let extID = dict["CFBundleIdentifier"] as? String,
			      !extID.isEmpty
			else { continue }
			pathByIdentifier[extID] = extURL
		}
		guard !pathByIdentifier.isEmpty else { return }

		let provisioned = try await AppleIDAccount.provisionExtensions(certificate, bundleIdentifiers: Array(pathByIdentifier.keys))
		for (extID, result) in provisioned {
			guard let extURL = pathByIdentifier[extID] else { continue }
			// If Apple's team suffix was appended during provisioning, keep the extension's Info.plist in sync.
			if result.bundleIdentifier != extID {
				let plistURL = extURL.appendingPathComponent("Info.plist")
				if let info = NSDictionary(contentsOf: plistURL)?.mutableCopy() as? NSMutableDictionary {
					info["CFBundleIdentifier"] = result.bundleIdentifier
					info.write(to: plistURL, atomically: true)
				}
			}
			try result.profile.write(to: extURL.appendingPathComponent("embedded.mobileprovision"), options: .atomic)
			Logger.misc.info("[\(self._uuid)] Provisioned kept extension \(result.bundleIdentifier)")
		}
	}

	/// Merges custom key/value entitlement overrides into `_options.appEntitlementsFile` (creating one if needed).
	func _applyCustomEntitlementsOverrides(in app: URL) async throws {
		var dict: [String: Any] = [:]
		if let chosen = _chosenEntitlements() {
			dict = chosen
		} else if let decoded = await _profile(),
		          let ents = decoded.Entitlements {
			dict = ents.mapValues { $0.value }
		}
		for (key, rawValue) in _options.customEntitlementsOverrides {
			let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
			guard !trimmed.isEmpty else { continue }
			dict[trimmed] = DeveloperToolsRules.parsePlistValue(rawValue)
		}
		try _useEntitlements(dict)
	}

	func _applyUniqueKeychainGroup(to app: URL) async throws {
		// Read from disk: the identifier may have changed since signing started.
		guard
			let decoded = await _profile(),
			let team = decoded.TeamIdentifier.first,
			let profile = decoded.Entitlements?.mapValues({ $0.value }),
			let bundleID = NSDictionary(contentsOf: app.appendingPathComponent("Info.plist"))?["CFBundleIdentifier"] as? String
		else { return }

		let entitlements = _chosenEntitlements() ?? profile
		let allowed = (profile[KeychainGroups.key] as? [Any] ?? []).compactMap { ($0 as? AnyCodable)?.value as? String ?? $0 as? String }
		guard let result = KeychainGroups.unique(in: entitlements, allowed: allowed, team: team, bundleID: bundleID) else {
			Logger.misc.warning("This profile doesn't allow a keychain group for \(bundleID)")
			return
		}
		try _useEntitlements(result)
	}

	func _mergeEntitlements(for app: URL, with options: Options) async throws {
		guard let appBinPath = Bundle(url: app)?.executableURL else {
			throw SigningFileHandlerError.appNotFound
		}

		guard
			let binaryProfile = LCGetMachOEntitlements(appBinPath.path),
			let binaryEntitlementsDict = (try? PropertyListSerialization.propertyList(
				from: binaryProfile,
				options: [],
				format: nil
			)) as? [String: Any]
		else {
			return
		}

		guard
			let ourEntitlements = await _profile(),
			let ourTeamIdentifier = ourEntitlements.TeamIdentifier.first
		else {
			return
		}
		let originalIdentifier = await MainActor.run { _app.identifier }
		let ourBundleIdentifer = options.appIdentifier ?? originalIdentifier

		var baseDictionary: [String: Any] = (ourEntitlements.Entitlements ?? [:]).mapValues { $0.value }
		let additionsDictionary: [String: Any] = binaryEntitlementsDict

		if let ourBundleIdentifer {
			func replaceWildcards(in value: Any, with newAppID: String) -> Any {
				if let stringValue = value as? String {
					return stringValue.replacingOccurrences(of: "*", with: newAppID)
				} else if let arrayValue = value as? [Any] {
					return arrayValue.map { replaceWildcards(in: $0, with: newAppID) }
				} else if let dictValue = value as? [String: Any] {
					return dictValue.mapValues { replaceWildcards(in: $0, with: newAppID) }
				} else if let anyCodable = value as? AnyCodable {
					let substituted = replaceWildcards(in: anyCodable.value, with: newAppID)
					return AnyCodable(substituted)
				}
				return value
			}

			baseDictionary = baseDictionary.reduce(into: [:]) { result, entry in
				let (key, value) = entry

				if
					key == "com.apple.developer.associated-domains" ||
					key == "application.identifier"
				{
					result[key] = value
					return
				}

				result[key] = replaceWildcards(
					in: value,
					with: ourBundleIdentifer
				)
			}
		}

		if let keychainGroups = additionsDictionary["keychain-access-groups"] as? [Any] {
			baseDictionary["keychain-access-groups"] = keychainGroups
		}

		let regex = try NSRegularExpression(pattern: "^[A-Z0-9]{10}\\.")

		if let groups = baseDictionary["keychain-access-groups"] as? [String] {
			let validGroups = groups.filter { group in
				let range = NSRange(location: 0, length: group.utf16.count)
				return regex.firstMatch(in: group, options: [], range: range) != nil
			}

			let updatedGroups = validGroups.map { group -> String in
				let range = NSRange(location: 0, length: group.utf16.count)
				if regex.firstMatch(in: group, options: [], range: range) != nil && group.count >= 11 {
					let suffix = group.suffix(from: group.index(group.startIndex, offsetBy: 11))
					return "\(ourTeamIdentifier).\(suffix)"
				}
				return group
			}

			baseDictionary["keychain-access-groups"] = updatedGroups
		}

		try _useEntitlements(baseDictionary)
	}
}
