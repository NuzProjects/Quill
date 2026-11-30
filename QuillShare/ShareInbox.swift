import Foundation
import Security

/// A one-link mailbox between the share extension and Quill.
///
/// It lives in the keychain group the widgets already share with the app, so a link
/// shared while Quill can't be opened directly is still there the next time Quill opens.
/// This file is kept the same in QuillShare/ShareInbox.swift and Quill/Services/Downloads/ShareInbox.swift.
enum ShareInbox {
	private static let service = "Quill.ShareInbox"
	private static let account = "pending-link"
	/// Links older than this are dropped instead of installed by surprise later.
	static let maxAge: TimeInterval = 15 * 60

	private struct Item: Codable {
		let url: String
		let date: Date
	}

	private static var cachedGroup: String??

	private static var accessGroup: String? {
		if let cachedGroup { return cachedGroup }
		let resolved = resolveAccessGroup()
		cachedGroup = .some(resolved)
		return resolved
	}

	/// Finds this team's keychain prefix the same way the widgets do.
	private static func resolveAccessGroup() -> String? {
		let probe: [String: Any] = [
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: "Feather.Widgets.probe",
			kSecAttrAccount as String: "probe",
			kSecReturnAttributes as String: true
		]
		var result: CFTypeRef?
		var status = SecItemCopyMatching(probe as CFDictionary, &result)
		if status == errSecItemNotFound {
			var add = probe
			add[kSecValueData as String] = Data()
			add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
			status = SecItemAdd(add as CFDictionary, &result)
		}
		guard
			status == errSecSuccess,
			let attributes = result as? [String: Any],
			let group = attributes[kSecAttrAccessGroup as String] as? String,
			let prefix = group.split(separator: ".").first
		else { return nil }
		return "\(prefix).feather.widgets"
	}

	private static func query() -> [String: Any]? {
		guard let accessGroup else { return nil }
		return [
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: service,
			kSecAttrAccount as String: account,
			kSecAttrAccessGroup as String: accessGroup
		]
	}

	@discardableResult
	static func put(_ url: URL) -> Bool {
		guard let query = query(), let data = try? JSONEncoder().encode(Item(url: url.absoluteString, date: Date())) else { return false }
		SecItemDelete(query as CFDictionary)
		var add = query
		add[kSecValueData as String] = data
		add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
		return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
	}

	/// Returns the waiting link, if it's recent, and empties the mailbox.
	static func take() -> URL? {
		guard var query = query() else { return nil }
		query[kSecReturnData as String] = true
		var result: CFTypeRef?
		guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
		query.removeValue(forKey: kSecReturnData as String)
		SecItemDelete(query as CFDictionary)
		guard let item = try? JSONDecoder().decode(Item.self, from: data), Date().timeIntervalSince(item.date) < maxAge else { return nil }
		return URL(string: item.url)
	}
}
