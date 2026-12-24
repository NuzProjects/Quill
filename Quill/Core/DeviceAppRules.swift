import Foundation

/// Reading what's installed on the phone: which apps were sideloaded, when each one really
/// expires, and which provisioning profiles no longer belong to anything.
enum DeviceAppRules {
	struct App: Identifiable, Equatable {
		let bundleID: String
		let name: String
		let version: String?
		/// `TEAMID.bundle.id`, from the app's entitlements.
		let applicationID: String?
		let signer: String?
		let type: String?
		let profileValidated: Bool

		var id: String { bundleID }
	}

	struct Profile: Identifiable, Equatable {
		let uuid: String
		let name: String
		/// `TEAMID.bundle.id`, which may end in `*`.
		let applicationID: String
		let expiration: Date

		var id: String { uuid }
	}

	// MARK: - Parsing

	static func app(from info: [String: Any]) -> App? {
		guard let bundleID = info["CFBundleIdentifier"] as? String, !bundleID.isEmpty else { return nil }
		return App(
			bundleID: bundleID,
			name: info["CFBundleDisplayName"] as? String ?? info["CFBundleName"] as? String ?? bundleID,
			version: info["CFBundleShortVersionString"] as? String,
			applicationID: (info["Entitlements"] as? [String: Any])?["application-identifier"] as? String,
			signer: info["SignerIdentity"] as? String,
			type: info["ApplicationType"] as? String,
			profileValidated: info["ProfileValidated"] as? Bool ?? false
		)
	}

	/// A `.mobileprovision` is a signed wrapper around a property list.
	static func profile(from data: Data) -> Profile? {
		guard
			let start = data.range(of: Data("<?xml".utf8)),
			let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
			let plist = (try? PropertyListSerialization.propertyList(
				from: data.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil
			)) as? [String: Any],
			let uuid = plist["UUID"] as? String,
			let expiration = plist["ExpirationDate"] as? Date,
			let applicationID = (plist["Entitlements"] as? [String: Any])?["application-identifier"] as? String
		else { return nil }
		return Profile(
			uuid: uuid,
			name: plist["Name"] as? String ?? uuid,
			applicationID: applicationID,
			expiration: expiration
		)
	}

	// MARK: - Rules

	/// Apps that didn't come from the App Store or TestFlight.
	static func isSideloaded(_ app: App, profiles: [Profile]) -> Bool {
		if let type = app.type, type != "User" { return false }
		let signer = app.signer ?? ""
		if signer == "Apple iPhone OS Application Signing" || signer == "TestFlight Beta Distribution" { return false }
		return app.profileValidated || !signer.isEmpty || expiration(of: app, in: profiles) != nil
	}

	/// When the app stops opening: the latest profile made for it, or else the latest
	/// wildcard profile that covers it.
	static func expiration(of app: App, in profiles: [Profile]) -> Date? {
		guard let applicationID = app.applicationID else { return nil }
		let exact = profiles.filter { $0.applicationID == applicationID }
		let matching = exact.isEmpty ? profiles.filter { covers($0.applicationID, applicationID) } : exact
		return matching.map(\.expiration).max()
	}

	/// Profiles that can be removed: expired ones, and ones no installed app or its extensions use.
	/// Returns nothing when the app list is empty, so a failed read can't mark everything unused.
	static func unusedProfiles(_ profiles: [Profile], apps: [App], now: Date) -> [Profile] {
		guard !apps.isEmpty else { return [] }
		return profiles.filter { profile in
			profile.expiration <= now || !apps.contains { uses($0, profile) }
		}
	}

	private static func uses(_ app: App, _ profile: Profile) -> Bool {
		var pattern = profile.applicationID
		var id = app.applicationID ?? app.bundleID
		// Without the app's team, compare bundle IDs only.
		if app.applicationID == nil, let dot = pattern.firstIndex(of: ".") {
			pattern = String(pattern[pattern.index(after: dot)...])
		}
		if covers(pattern, id) { return true }
		// App extensions have their own profiles, named under the app's ID.
		id += "."
		return pattern.hasPrefix(id)
	}

	private static func covers(_ pattern: String, _ id: String) -> Bool {
		pattern.hasSuffix("*") ? id.hasPrefix(pattern.dropLast()) : pattern == id
	}
}
