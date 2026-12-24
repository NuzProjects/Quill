import Foundation

/// The parts of the Discover page that don't need the app: sorting apps into categories,
/// ranking search results, merging the same app from several sources, and remembering
/// which apps are new.
enum DiscoverCategory: String, CaseIterable, Identifiable {
	case games, emulators, entertainment, music, photoVideo, social, utilities, developer, lifestyle, other

	var id: String { rawValue }

	/// Words that give away a category when a source doesn't say. Emulators come first so
	/// "Game Boy emulator" doesn't land in Games.
	private static let keywords: [(DiscoverCategory, Set<String>)] = [
		(.emulators, ["emulator", "emulators", "emulation", "delta", "ppsspp", "retroarch", "dolphin", "provenance", "melonds", "flycast", "folium", "ignited", "utm", "mame", "nintendo", "playstation", "gameboy"]),
		(.music, ["music", "spotify", "soundcloud", "audio", "deezer", "tidal", "podcast", "podcasts", "radio"]),
		(.photoVideo, ["photo", "photos", "camera", "video", "editor", "capcut", "lightroom", "picsart", "vsco"]),
		(.social, ["social", "chat", "messenger", "messaging", "discord", "instagram", "twitter", "reddit", "tiktok", "snapchat", "telegram", "whatsapp", "facebook"]),
		(.entertainment, ["youtube", "netflix", "anime", "manga", "movies", "movie", "stream", "streaming", "tv", "twitch", "stremio", "comics"]),
		(.games, ["game", "games", "minecraft", "geometry", "arcade", "puzzle"]),
		(.developer, ["developer", "terminal", "compiler", "ide", "ssh", "debugger", "jit", "shell"]),
		(.utilities, ["utility", "utilities", "tool", "tools", "file", "files", "manager", "vpn", "browser", "keyboard", "signer", "installer", "downloader", "cleaner", "calculator", "sideload", "sideloading"]),
		(.lifestyle, ["fitness", "health", "weather", "food", "travel", "shopping", "wallpaper", "wallpapers"])
	]

	/// - Parameters:
	///   - declared: the category the source gives, if any.
	///   - name: app name. `subtitle`: its one line description.
	static func classify(declared: String?, name: String, subtitle: String?) -> DiscoverCategory {
		let words = Set(DiscoverText.words(name) + DiscoverText.words(subtitle ?? ""))
		let mapped = declared.flatMap(Self.fromDeclared)

		// Sources usually file emulators under Games.
		if mapped == nil || mapped == .games || mapped == .other,
		   !words.isDisjoint(with: keywords[0].1) {
			return .emulators
		}
		if let mapped, mapped != .other { return mapped }

		// The name says more than the description ("Music Game" is judged by both, name first).
		for source in [Set(DiscoverText.words(name)), words] {
			for (category, matches) in keywords where !source.isDisjoint(with: matches) {
				return category
			}
		}
		return .other
	}

	static func fromDeclared(_ raw: String) -> DiscoverCategory? {
		let key = DiscoverText.words(raw).joined()
		switch key {
		case "games", "game": return .games
		case "emulators", "emulator": return .emulators
		case "entertainment": return .entertainment
		case "music": return .music
		case "photovideo", "photoandvideo", "photo", "video": return .photoVideo
		case "social", "socialnetworking": return .social
		case "utilities", "utility", "productivity", "tools": return .utilities
		case "developer", "developertools", "development": return .developer
		case "lifestyle", "health", "healthfitness": return .lifestyle
		case "other": return .other
		default: return nil
		}
	}
}

enum DiscoverText {
	/// Lowercased, accent-free form used for every comparison.
	static func fold(_ text: String) -> String {
		text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
	}

	static func words(_ text: String) -> [String] {
		fold(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
	}

	/// True when `a` turns into `b` with at most one typo: a wrong, missing, extra or swapped letter.
	static func isOneTypoApart(_ a: String, _ b: String) -> Bool {
		let a = Array(a), b = Array(b)
		guard abs(a.count - b.count) <= 1 else { return false }
		var start = 0
		while start < a.count, start < b.count, a[start] == b[start] { start += 1 }
		if start == a.count || start == b.count { return true }
		if a.count == b.count {
			if a[(start + 1)...] == b[(start + 1)...] { return true }
			return start + 1 < a.count
				&& a[start] == b[start + 1]
				&& a[start + 1] == b[start]
				&& a[(start + 2)...] == b[(start + 2)...]
		}
		return a.count > b.count
			? a[(start + 1)...] == b[start...]
			: a[start...] == b[(start + 1)...]
	}
}

/// The searchable text of one app, folded once so typing stays quick with large sources.
struct DiscoverSearchFields {
	let name: String
	let nameWords: [String]
	let squashedName: String
	let developer: String
	let identifier: String
	let details: String

	init(name: String, developer: String?, identifier: String?, details: [String?]) {
		self.name = DiscoverText.fold(name)
		nameWords = DiscoverText.words(name)
		squashedName = nameWords.joined()
		self.developer = DiscoverText.fold(developer ?? "")
		self.identifier = DiscoverText.fold(identifier ?? "")
		self.details = DiscoverText.fold(details.compactMap { $0 }.joined(separator: " "))
	}

	/// How well the app matches, higher is better. `nil` when any word of the query matches nothing.
	func score(_ query: String) -> Int? {
		let folded = DiscoverText.fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
		let tokens = DiscoverText.words(folded)
		guard !tokens.isEmpty else { return nil }

		var total = 0
		if name == folded { total += 1000 }
		else if name.hasPrefix(folded) { total += 500 }

		for token in tokens {
			if nameWords.contains(token) { total += 100 }
			else if nameWords.contains(where: { $0.hasPrefix(token) }) { total += 80 }
			else if squashedName.contains(token) { total += 60 }
			else if developer.contains(token) { total += 30 }
			else if identifier.contains(token) { total += 20 }
			else if details.contains(token) { total += 10 }
			else if token.count >= 4, nameWords.contains(where: { DiscoverText.isOneTypoApart(token, $0) }) { total += 5 }
			else { return nil }
		}
		return total
	}
}

enum DiscoverMerge {
	/// Listings count as the same app only when both bundle ID and name match, because
	/// tweaked versions of one app often share a bundle ID.
	static func key(identifier: String?, name: String) -> String? {
		guard let identifier, !identifier.isEmpty else { return nil }
		return identifier.lowercased() + "|" + DiscoverText.words(name).joined()
	}

	/// Keeps the newest listing of each app, in the order apps were first met.
	/// - Returns: indices into `listings` and how many sources carry each one.
	static func merge(_ listings: [(key: String?, date: Date?, source: String)]) -> [(index: Int, sources: Int)] {
		var order: [String] = []
		var best: [String: Int] = [:]
		var sources: [String: Set<String>] = [:]
		for (index, listing) in listings.enumerated() {
			let key = listing.key ?? "#\(index)"
			sources[key, default: []].insert(listing.source)
			guard let current = best[key] else {
				order.append(key)
				best[key] = index
				continue
			}
			if (listing.date ?? .distantPast) > (listings[current].date ?? .distantPast) {
				best[key] = index
			}
		}
		return order.compactMap { key in
			best[key].map { ($0, sources[key]?.count ?? 1) }
		}
	}
}

/// When Quill first saw each app in each source. Everything in a source counts as old the
/// first time the source is seen, so adding a source doesn't mark all of its apps new.
struct DiscoverHistory: Codable, Equatable {
	static let newFor: TimeInterval = 14 * 24 * 60 * 60

	private(set) var sources: [String: [String: Date]] = [:]

	/// - Returns: whether anything changed and needs saving.
	@discardableResult
	mutating func record(source: String, apps: [String], now: Date) -> Bool {
		guard !apps.isEmpty else { return false }
		let isKnownSource = sources[source] != nil
		var seen = sources[source] ?? [:]
		var changed = false
		for app in apps where seen[app] == nil {
			seen[app] = isKnownSource ? now : .distantPast
			changed = true
		}
		if changed { sources[source] = seen }
		return changed
	}

	/// When the app appeared, if that was recent enough to call it new.
	func newSince(source: String, app: String, now: Date) -> Date? {
		guard let date = sources[source]?[app], now.timeIntervalSince(date) < Self.newFor else { return nil }
		return date
	}
}
