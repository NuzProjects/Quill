import Foundation

/// What an app data backup may contain, and which apps iOS lets Quill read.
enum AppDataRules {
	enum Access: String, Codable {
		/// Documents and Library, for apps signed with `get-task-allow`.
		case full
		/// Only Documents, for apps that share it with the Files app.
		case documents

		var roots: [String] { self == .full ? ["Documents", "Library"] : ["Documents"] }
	}

	struct Manifest: Codable, Equatable {
		var bundleID: String
		var name: String
		var version: String?
		var access: Access
		var date: Date
		var fileCount: Int
		var byteCount: Int64
	}

	/// Folders iOS rebuilds by itself, so they would only make backups bigger.
	static let skipped = ["Library/Caches", "Library/SplashBoard"]

	/// nil when iOS won't let another program read the app's files.
	static func access(for info: [String: Any]) -> Access? {
		if (info["Entitlements"] as? [String: Any])?["get-task-allow"] as? Bool == true { return .full }
		if info["UIFileSharingEnabled"] as? Bool == true { return .documents }
		return nil
	}

	/// True when `path`, relative to the app's container, belongs in a backup.
	/// Rejects anything that could reach outside the folders being copied.
	static func includes(_ path: String, access: Access) -> Bool {
		let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
		guard
			let root = parts.first,
			access.roots.contains(root),
			!parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." || $0.contains("\0") })
		else { return false }
		return !skipped.contains { path == $0 || path.hasPrefix($0 + "/") }
	}

	/// The folders a file sits in, outermost first: `a/b/c` gives `a` and `a/b`.
	static func parents(of path: String) -> [String] {
		let parts = path.split(separator: "/").map(String.init)
		guard parts.count > 1 else { return [] }
		return (1..<parts.count).map { parts[0..<$0].joined(separator: "/") }
	}

	/// A file name that is safe on disk and still says which app and when.
	static func fileName(appName: String, date: Date, timeZone: TimeZone = .current) -> String {
		let cleaned = String(appName.map { $0.isLetter || $0.isNumber || " -_".contains($0) ? $0 : "-" })
			.trimmingCharacters(in: .whitespaces)
		let formatter = DateFormatter()
		formatter.locale = Locale(identifier: "en_US_POSIX")
		formatter.timeZone = timeZone
		formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
		return "\(cleaned.isEmpty ? "App" : String(cleaned.prefix(60))) \(formatter.string(from: date))"
	}
}
