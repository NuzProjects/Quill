import Foundation

/// The parts of the tweak store that don't need a phone: reading package lists,
/// comparing versions and remembering which tweaks go with which app.
enum TweakRules {
	static let extensions = ["deb", "dylib"]

	static func isTweak(_ name: String) -> Bool {
		extensions.contains((name as NSString).pathExtension.lowercased())
	}

	/// The saved tweak a path belongs to, whichever app container the path was written from.
	static func libraryID(fromPath path: String) -> String? {
		let parts = path.split(separator: "/").map(String.init)
		guard parts.count >= 4 else { return nil }
		let tail = Array(parts.suffix(4))
		guard tail[0] == "Quill", tail[1] == "Tweaks", UUID(uuidString: tail[2]) != nil else { return nil }
		return tail[2]
	}

	/// The tweaks to remember for an app after it's signed. Signing a fresh copy decides
	/// the list. Re-signing a signed copy can only add to it, because the earlier tweaks
	/// are already inside the app.
	static func remembered(previous: [String]?, chosen: [String], inputWasSigned: Bool) -> [String]? {
		guard inputWasSigned else { return chosen.isEmpty && previous == nil ? nil : chosen }
		guard !chosen.isEmpty else { return previous }
		let old = previous ?? []
		return old + chosen.filter { !old.contains($0) }
	}

	/// Compares versions the way Debian packages order them ("1.10" is newer than "1.9",
	/// and "1.0~beta" is older than "1.0").
	static func compare(_ a: String, _ b: String) -> ComparisonResult {
		let left = Array(a.drop { $0 == "v" || $0 == "V" }), right = Array(b.drop { $0 == "v" || $0 == "V" })
		var i = 0, j = 0
		func order(_ c: Character?) -> Int {
			guard let c else { return 0 }
			if c == "~" { return -1 }
			if c.isNumber { return 0 }
			if c.isLetter { return Int(c.unicodeScalars.first!.value) }
			return Int(c.unicodeScalars.first!.value) + 256
		}
		while i < left.count || j < right.count {
			while (i < left.count && !left[i].isNumber) || (j < right.count && !right[j].isNumber) {
				let x = order(i < left.count ? left[i] : nil), y = order(j < right.count ? right[j] : nil)
				if x != y { return x < y ? .orderedAscending : .orderedDescending }
				i += 1; j += 1
			}
			var x = "", y = ""
			while i < left.count, left[i].isNumber { x.append(left[i]); i += 1 }
			while j < right.count, right[j].isNumber { y.append(right[j]); j += 1 }
			let n = x.drop { $0 == "0" }, m = y.drop { $0 == "0" }
			if n.count != m.count { return n.count < m.count ? .orderedAscending : .orderedDescending }
			if String(n) != String(m) { return String(n) < String(m) ? .orderedAscending : .orderedDescending }
		}
		return .orderedSame
	}

	/// A download address from a source. Only https is accepted.
	static func downloadURL(_ path: String, relativeTo base: URL) -> URL? {
		let text = path.trimmingCharacters(in: .whitespaces)
		guard !text.isEmpty else { return nil }
		let encoded = text.addingPercentEncoding(withAllowedCharacters: CharacterSet.urlQueryAllowed.union(CharacterSet(charactersIn: "#%"))) ?? text
		let folder = base.absoluteString.hasSuffix("/") ? base : URL(string: base.absoluteString + "/") ?? base
		guard let url = URL(string: encoded, relativeTo: folder)?.absoluteURL, url.scheme == "https" else { return nil }
		return url
	}

	/// What the person typed for a repository, tidied into its base address.
	static func repositoryURL(_ input: String) -> URL? {
		var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !text.isEmpty else { return nil }
		if !text.contains("://") { text = "https://" + text }
		if text.lowercased().hasPrefix("http://") { text = "https://" + text.dropFirst(7) }
		guard var parts = URLComponents(string: text), parts.scheme?.lowercased() == "https",
			  let host = parts.host, host.contains("."), parts.user == nil, parts.password == nil else { return nil }
		parts.query = nil
		parts.fragment = nil
		var path = parts.path
		for index in ["/Packages.bz2", "/Packages.gz", "/Packages.xz", "/Packages"] where path.hasSuffix(index) {
			path.removeLast(index.count)
		}
		while path.hasSuffix("/") { path.removeLast() }
		parts.path = path
		return parts.url
	}
}

/// One tweak offered by a source.
struct TweakPackage: Identifiable, Equatable {
	/// The package name in an APT repository, or the file name without its version on GitHub.
	let id: String
	let name: String
	let version: String
	let summary: String
	let fileName: String
	let url: URL
	var sha256: String? = nil
	var needs: [String] = []
}

enum APTIndex {
	/// Reads a repository's `Packages` file, keeping the newest free version of each iOS package.
	static func packages(_ text: String, base: URL) -> [TweakPackage] {
		var newest: [String: TweakPackage] = [:]
		var fields: [String: String] = [:]
		var last = ""
		func flush() {
			defer { fields = [:]; last = "" }
			guard let id = fields["package"], let version = fields["version"], let file = fields["filename"],
				  ["iphoneos-arm", "iphoneos-arm64", "iphoneos-arm64e", "all"].contains(fields["architecture"] ?? ""),
				  !(fields["tag"] ?? "").contains("cydia::commercial"),
				  let url = TweakRules.downloadURL(file, relativeTo: base), url.pathExtension.lowercased() == "deb"
			else { return }
			if let existing = newest[id], TweakRules.compare(existing.version, version) != .orderedAscending { return }
			let provided = ["mobilesubstrate", "firmware", "preferenceloader", "ellekit", "cy+cpu.arm64", "cy+os.ios", "cy+kernel.darwin"]
			let needs = (fields["depends"] ?? "").split(separator: ",").compactMap { item -> String? in
				let name = item.split(whereSeparator: { $0 == " " || $0 == "(" || $0 == "|" }).first.map(String.init)
				guard let name, !provided.contains(name.lowercased()) else { return nil }
				return name
			}
			newest[id] = TweakPackage(
				id: id, name: fields["name"] ?? id, version: version, summary: fields["description"] ?? "",
				fileName: url.lastPathComponent, url: url, sha256: fields["sha256"]?.lowercased(), needs: needs
			)
		}
		// "\r\n" is a single character in Swift, so split on anything that ends a line.
		for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
			if line.trimmingCharacters(in: .whitespaces).isEmpty { flush(); continue }
			if line.first == " " || line.first == "\t" { continue }
			guard let colon = line.firstIndex(of: ":") else { continue }
			last = line[..<colon].lowercased()
			fields[last] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
		}
		flush()
		return newest.values.sorted { $0.name.lowercased() < $1.name.lowercased() }
	}
}

enum GitHubTweaks {
	/// A release asset's name without its version and architecture, so the same tweak
	/// can be found again in a later release.
	static func packageID(_ fileName: String) -> String {
		let ext = (fileName as NSString).pathExtension.lowercased()
		let stem = (fileName as NSString).deletingPathExtension.lowercased()
			.replacingOccurrences(of: #"iphoneos-arm(64e?)?"#, with: "", options: .regularExpression)
			.replacingOccurrences(of: #"(?<![a-z])v?\d+(\.\d+)+([-+~][a-z0-9.]+)?|(?<![a-z0-9])v\d+"#, with: "", options: .regularExpression)
			.trimmingCharacters(in: CharacterSet(charactersIn: "_-. +~"))
		return stem.isEmpty ? fileName.lowercased() : "\(stem).\(ext)"
	}

	/// The newest .deb or .dylib of each kind. Releases are given newest first.
	static func packages(_ releases: [GitHubRelease]) -> [TweakPackage] {
		var seen: Set<String> = []
		var result: [TweakPackage] = []
		for release in releases where !release.draft && !release.prerelease {
			for asset in release.assets where TweakRules.isTweak(asset.name)
				&& asset.browser_download_url.scheme == "https" && asset.browser_download_url.host == "github.com" {
				let id = packageID(asset.name)
				guard seen.insert(id).inserted else { continue }
				result.append(TweakPackage(
					id: id, name: (asset.name as NSString).deletingPathExtension, version: release.tag_name,
					summary: release.name ?? "", fileName: asset.name, url: asset.browser_download_url
				))
			}
		}
		return result
	}
}
