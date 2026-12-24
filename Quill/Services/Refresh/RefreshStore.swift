import Foundation

/// What auto-refresh remembers between launches: its settings, and what Quill last put on this device.
@MainActor
enum RefreshStore {
	static let enabledKey = "Quill.autoRefresh.enabled"
	static let leadDaysKey = "Quill.autoRefresh.leadDays"
	private static let choicesKey = "Quill.autoRefresh.apps"
	private static let installedKey = "Quill.autoRefresh.installed"
	private static let failedKey = "Quill.autoRefresh.failed"

	private static var defaults: UserDefaults { .standard }

	static var isEnabled: Bool { defaults.bool(forKey: enabledKey) }

	static var leadDays: Int {
		defaults.object(forKey: leadDaysKey) as? Int ?? RefreshRules.defaultLeadDays
	}

	/// Apps Quill has installed are included unless switched off. Others have to be switched on,
	/// so an app that was only signed, or deleted from the Home Screen, isn't installed by surprise.
	static func isIncluded(_ identifier: String) -> Bool {
		(defaults.dictionary(forKey: choicesKey) as? [String: Bool])?[identifier]
			?? (installedExpiry(identifier) != nil || identifier == Bundle.main.bundleIdentifier)
	}

	static func setIncluded(_ included: Bool, _ identifier: String) {
		_set(included, for: identifier, in: choicesKey)
	}

	/// When the copy on the Home Screen stops opening.
	static func installedExpiry(_ identifier: String) -> Date? {
		(defaults.dictionary(forKey: installedKey) as? [String: Date])?[identifier]
	}

	static func recordInstalled(_ identifier: String, expiry: Date) {
		_set(expiry, for: identifier, in: installedKey)
		_set(nil, for: identifier, in: failedKey)
	}

	static func lastFailure(_ identifier: String) -> Date? {
		(defaults.dictionary(forKey: failedKey) as? [String: Date])?[identifier]
	}

	static func recordFailure(_ identifier: String) {
		_set(Date(), for: identifier, in: failedKey)
	}

	private static func _set(_ value: Any?, for identifier: String, in key: String) {
		var all = defaults.dictionary(forKey: key) ?? [:]
		all[identifier] = value
		defaults.set(all, forKey: key)
	}
}
