import Foundation

/// Gives each signed app a keychain group of its own, so apps signed with the same
/// certificate can't read each other's saved items.
enum KeychainGroups {
	static let key = "keychain-access-groups"

	/// The entitlements with the app's own group, or nil when the profile doesn't allow it.
	static func unique(in entitlements: [String: Any], allowed: [String], team: String, bundleID: String) -> [String: Any]? {
		guard !team.isEmpty, !bundleID.isEmpty else { return nil }
		let group = "\(team).\(bundleID)"
		guard allowed.contains(where: { permits($0, group) }) else { return nil }
		var result = entitlements
		result[key] = [group]
		return result
	}

	static func permits(_ pattern: String, _ group: String) -> Bool {
		pattern.hasSuffix("*") ? group.hasPrefix(String(pattern.dropLast())) : pattern == group
	}
}
