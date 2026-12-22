import Foundation

/// Sorts out what a certificate seller's download contains. Sellers name and package files differently,
/// so this looks at the contents when the name doesn't say.
enum SellerFiles {
	enum Kind: Equatable {
		case key, profile, zip, note, other
	}

	static func kind(name: String, data: Data) -> Kind {
		let file = name.lowercased() as NSString
		switch file.pathExtension {
		case "p12", "pfx": return .key
		case "mobileprovision": return .profile
		case "zip": return .zip
		case "txt": return .note
		default: break
		}
		if file.lastPathComponent.contains("password") { return .note }
		if data.starts(with: [0x50, 0x4B, 0x03, 0x04]) { return .zip }
		if data.range(of: Data("<plist".utf8)) != nil, data.range(of: Data("<key>TeamIdentifier</key>".utf8)) != nil { return .profile }
		// A PKCS#12 file is a DER sequence with a two-byte length, followed by version 3.
		if data.count > 7, data.starts(with: [0x30, 0x82]), Array(data.prefix(7).suffix(3)) == [0x02, 0x01, 0x03] { return .key }
		return .other
	}

	/// Possible passwords in a note: anything labelled as one, or the whole note when it's a single line.
	static func passwords(in note: String) -> [String] {
		let lines = note.components(separatedBy: .newlines)
			.map { $0.trimmingCharacters(in: .whitespaces) }
			.filter { !$0.isEmpty }
		var found: [String] = []
		for line in lines where line.lowercased().contains("password") {
			guard let separator = line.firstIndex(where: { ":=：".contains($0) }) else { continue }
			let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
			if !value.isEmpty { found.append(value) }
		}
		if found.isEmpty, lines.count == 1 { found = lines }
		return found
	}

	/// The certificate and profile to use from one download, preferring two that sit in the same folder.
	static func pair(keys: [URL], profiles: [URL]) -> (key: URL?, profile: URL?) {
		let keys = keys.sorted { $0.path < $1.path }
		let profiles = profiles.sorted { $0.path < $1.path }
		for key in keys {
			if let profile = profiles.first(where: { $0.deletingLastPathComponent() == key.deletingLastPathComponent() }) {
				return (key, profile)
			}
		}
		return (keys.first, profiles.first)
	}

	/// Turns what was typed into an https address, or nil when it isn't a website.
	static func address(_ typed: String) -> URL? {
		var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
		if text.lowercased().hasPrefix("http://") { text.removeFirst(7) }
		if !text.lowercased().hasPrefix("https://") { text = "https://" + text }
		guard !text.contains(" "), let url = URL(string: text), let host = url.host, host.contains(".") else { return nil }
		return url
	}
}
