import Foundation
import SwiftUI
import AltSourceKit
import NimbleViews

/// Every app from every source, merged, categorised and ready to search.
struct DiscoverCatalog {
	struct Entry: Identifiable {
		let id: String
		let sourceURL: URL?
		let source: ASRepository
		let app: ASRepository.App
		let category: DiscoverCategory
		let date: Date?
		let newSince: Date?
		let sourceCount: Int
		let search: DiscoverSearchFields
	}

	/// How far back "Recently Updated" reaches.
	static let recentFor: TimeInterval = 30 * 24 * 60 * 60

	var entries: [Entry] = []
	var new: [Entry] = []
	var updated: [Entry] = []
	var categories: [(category: DiscoverCategory, apps: [Entry])] = []

	var isEmpty: Bool { entries.isEmpty }

	func results(for query: String, limit: Int = 100) -> [Entry] {
		entries
			.compactMap { entry in entry.search.score(query).map { (entry, $0) } }
			.sorted {
				$0.1 != $1.1
					? $0.1 > $1.1
					: ($0.0.date ?? .distantPast) > ($1.0.date ?? .distantPast)
			}
			.prefix(limit)
			.map(\.0)
	}

	static func build(_ repositories: [(url: URL?, repository: ASRepository)], history: DiscoverHistory, now: Date = Date()) -> DiscoverCatalog {
		var listings: [(url: URL?, repository: ASRepository, app: ASRepository.App)] = []
		for (url, repository) in repositories {
			for app in repository.apps {
				listings.append((url, repository, app))
			}
		}

		let merged = DiscoverMerge.merge(listings.map {
			(
				key: DiscoverMerge.key(identifier: $0.app.id, name: $0.app.currentName),
				date: $0.app.currentDate?.date,
				source: $0.url?.absoluteString ?? ""
			)
		})

		// An app is only new if no source has had it for longer.
		var seenLongAgo: Set<String> = []
		var newDates: [String: Date] = [:]
		for listing in listings {
			guard let key = DiscoverMerge.key(identifier: listing.app.id, name: listing.app.currentName) else { continue }
			let source = listing.url?.absoluteString ?? ""
			if let since = history.newSince(source: source, app: historyKey(listing.app), now: now) {
				newDates[key] = max(newDates[key] ?? since, since)
			} else {
				seenLongAgo.insert(key)
			}
		}

		let entries = merged.map { item -> Entry in
			let (url, repository, app) = listings[item.index]
			let key = DiscoverMerge.key(identifier: app.id, name: app.currentName)
			let newSince: Date? = if let key {
				seenLongAgo.contains(key) ? nil : newDates[key]
			} else {
				history.newSince(source: url?.absoluteString ?? "", app: historyKey(app), now: now)
			}
			return Entry(
				id: "\(url?.absoluteString ?? "")|\(app.uuid.uuidString)",
				sourceURL: url,
				source: repository,
				app: app,
				category: .classify(declared: app.category, name: app.currentName, subtitle: app.subtitle),
				date: app.currentDate?.date,
				newSince: newSince,
				sourceCount: item.sources,
				search: DiscoverSearchFields(
					name: app.currentName,
					developer: app.developer,
					identifier: app.id,
					details: [app.subtitle, app.description, app.localizedDescription]
				)
			)
		}

		var catalog = DiscoverCatalog()
		catalog.entries = entries
		catalog.new = entries
			.filter { $0.newSince != nil }
			.sorted { ($0.newSince!, $0.date ?? .distantPast) > ($1.newSince!, $1.date ?? .distantPast) }
		catalog.updated = entries
			.filter { entry in
				// Some sources date releases in the future; those would sit at the top forever.
				guard let date = entry.date, entry.newSince == nil else { return false }
				let age = now.timeIntervalSince(date)
				return age < recentFor && age > -24 * 60 * 60
			}
			.sorted { $0.date! > $1.date! }
		let grouped = Dictionary(grouping: entries, by: \.category)
		catalog.categories = DiscoverCategory.allCases.compactMap { category in
			grouped[category].map { (category, $0) }
		}
		return catalog
	}

	static func historyKey(_ app: ASRepository.App) -> String {
		app.id.map { "\($0)|\(app.currentName)" } ?? app.currentName
	}
}

extension DiscoverCategory {
	var title: String {
		switch self {
		case .games: .localized("Games")
		case .emulators: .localized("Emulators")
		case .entertainment: .localized("Entertainment")
		case .music: .localized("Music")
		case .photoVideo: .localized("Photo & Video")
		case .social: .localized("Social")
		case .utilities: .localized("Utilities")
		case .developer: .localized("Developer")
		case .lifestyle: .localized("Lifestyle")
		case .other: .localized("Other")
		}
	}

	var icon: String {
		switch self {
		case .games: "gamecontroller"
		case .emulators: "dpad"
		case .entertainment: "play.tv"
		case .music: "music.note"
		case .photoVideo: "camera"
		case .social: "bubble.left.and.bubble.right"
		case .utilities: "wrench.and.screwdriver"
		case .developer: "hammer"
		case .lifestyle: "heart"
		case .other: "square.grid.2x2"
		}
	}
}

@MainActor
final class DiscoverModel: ObservableObject {
	static let shared = DiscoverModel()

	@Published private(set) var catalog = DiscoverCatalog()
	@Published private(set) var hasBuilt = false

	private static let historyURL = FileManager.default
		.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
		.appendingPathComponent("DiscoverHistory.json")

	private var _history: DiscoverHistory
	private var _generation = 0

	private init() {
		_history = (try? JSONDecoder().decode(DiscoverHistory.self, from: Data(contentsOf: Self.historyURL))) ?? DiscoverHistory()
	}

	/// Rebuilds off the main thread. A newer call wins over one still running.
	func rebuild(_ repositories: [(url: URL?, repository: ASRepository)]) async {
		guard !repositories.isEmpty else {
			_generation += 1
			catalog = DiscoverCatalog()
			return
		}

		var changed = false
		let now = Date()
		for (url, repository) in repositories {
			guard let url else { continue }
			if _history.record(source: url.absoluteString, apps: repository.apps.map(DiscoverCatalog.historyKey), now: now) {
				changed = true
			}
		}
		if changed { _save() }

		_generation += 1
		let generation = _generation
		let history = _history
		let built = await Task.detached(priority: .userInitiated) {
			DiscoverCatalog.build(repositories, history: history)
		}.value
		guard generation == _generation else { return }
		catalog = built
		hasBuilt = true
	}

	private func _save() {
		let folder = Self.historyURL.deletingLastPathComponent()
		try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		try? JSONEncoder().encode(_history).write(to: Self.historyURL, options: .atomic)
	}
}
