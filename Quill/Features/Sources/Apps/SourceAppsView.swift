import SwiftUI
import AltSourceKit
import NimbleViews
import UIKit

extension SourceAppsView {
	enum SortOption: String, CaseIterable {
		case `default`
		case name
		case newest
		case oldest

		var displayName: String {
			switch self {
			case .default: .localized("Default")
			case .name: .localized("Name")
			case .newest: .localized("Newest First")
			case .oldest: .localized("Oldest First")
			}
		}

		var icon: String {
			switch self {
			case .default: "list.bullet"
			case .name: "textformat"
			case .newest: "arrow.down"
			case .oldest: "arrow.up"
			}
		}
	}
}

struct SourceAppsView: View {
	@AppStorage("Quill.sourceAppsSort") private var _sortRaw: String = SortOption.default.rawValue
	@State private var _selectedRoute: SourceAppRoute?

	@State var isLoading = true
	@State private var _searchText = ""

	private var _navigationTitle: String {
		if let titleOverride {
			titleOverride
		} else if object.count == 1 {
			object[0].name ?? .localized("Unknown")
		} else {
			.localized("All Repositories")
		}
	}

	var object: [AltSource]
	var titleOverride: String?
	@ObservedObject var viewModel: SourcesViewModel
	@State private var _sourceContexts: [SourceRepositoryContext]?
	/// The filtered, sorted rows, worked out off the main thread so big sources don't stall typing.
	@State private var _entries: [AppEntry]?
	@State private var _revision = 0
	@State private var _entriesKey: EntriesKey?

	var body: some View {
		ZStack {
			if
				let contexts = _sourceContexts,
				!contexts.isEmpty,
				let apps = _entries
			{
				NBListAdaptable {
					if
						contexts.count == 1,
						let news = contexts[0].repository.news,
						!news.isEmpty
					{
						SourceNewsView(news: news)
							.listRowInsets(EdgeInsets())
							.listRowSeparator(.hidden)
					}

					NBSection(
						.localized("Apps"),
						secondary: apps.count.description
					) {
						ForEach(Array(apps.enumerated()), id: \.element.id) { index, entry in
							Button {
								_selectedRoute = SourceAppRoute(sourceURL: entry.sourceURL, source: entry.source, app: entry.app)
							} label: {
								SourceAppsCellView(sourceURL: entry.sourceURL, source: entry.source, app: entry.app)
							}
							.buttonStyle(.plain)
							.contextMenu { _contextMenu(for: entry) }
							.nbRowSeparators(index: index, count: apps.count)
						}
					}
				}
			} else if _sourceContexts?.isEmpty == true, !isLoading, viewModel.isFinished {
				VStack(spacing: 10) {
					Image(systemName: "exclamationmark.icloud")
						.font(.largeTitle)
						.foregroundStyle(Color(uiColor: .secondaryLabel))
					Text("Couldn't Load Source")
						.font(.headline)
					Text("Check your connection, then pull to refresh in Sources.")
						.font(.subheadline)
						.foregroundStyle(Color(uiColor: .secondaryLabel))
						.multilineTextAlignment(.center)
				}
				.padding()
			} else {
				ProgressView()
			}
		}
		// Fades from the spinner to the list instead of swapping in one frame.
		.animation(.easeInOut(duration: 0.25), value: _entries == nil)
		.navigationTitle(_navigationTitle)
		.searchable(text: $_searchText, placement: .platform())
		.toolbarTitleMenu {
			if
				let _sourceContexts,
				_sourceContexts.count == 1
			{
				if let url = _sourceContexts[0].repository.website {
					Button(.localized("Visit Website"), systemImage: "globe") {
						UIApplication.open(url)
					}
				}

				if let url = _sourceContexts[0].repository.patreonURL {
					Button(.localized("Visit Patreon"), systemImage: "dollarsign.circle") {
						UIApplication.open(url)
					}
				}
			}

			Divider()

			Button(.localized("Copy"), systemImage: "doc.on.doc") {
				guard !object.isEmpty else {
					UIAlertController.showAlertWithOk(
						title: .localized("Error"),
						message: .localized("No sources to copy")
					)
					return
				}
				UIPasteboard.general.string = object.compactMap {
					$0.sourceURL?.absoluteString
				}.joined(separator: "\n")
				ClipboardImport.markOwnCopy()
				UIAlertController.showAlertWithOk(
					title: .localized("Success"),
					message: .localized("Sources copied to clipboard")
				)
			}
		}
		.toolbar {
			ToolbarItem(placement: .topBarTrailing) {
				Menu {
					Picker(selection: $_sortRaw.animation(.snappy)) {
						ForEach(SortOption.allCases, id: \.self) { option in
							Label(option.displayName, systemImage: option.icon).tag(option.rawValue)
						}
					} label: {
						Text(.localized("Sort By"))
					}
				} label: {
					Image(systemName: "line.3.horizontal.decrease")
				}
				.accessibilityLabel(String.localized("Sort By"))
			}
		}
		.onReceive(viewModel.$sources) { _load($0) }
		.task(id: EntriesKey(revision: _revision, search: _searchText, sort: _sortOption)) {
			await _buildEntries()
		}
		.navigationDestinationIfAvailable(item: $_selectedRoute) { route in
			SourceAppsDetailView(
				sourceURL: route.sourceURL,
				source: route.source,
				app: route.app
			)
		}
	}

	private func _load(_ repositories: [AltSource: ASRepository]) {
		let loaded = object.compactMap { source -> SourceRepositoryContext? in
			guard let repository = repositories[source] else { return nil }
			return SourceRepositoryContext(sourceURL: source.sourceURL, repository: repository)
		}
		isLoading = false
		guard loaded != _sourceContexts else { return }
		_sourceContexts = loaded
		_revision += 1
	}

	private func _buildEntries() async {
		guard let contexts = _sourceContexts else { return }
		let key = EntriesKey(revision: _revision, search: _searchText, sort: _sortOption)
		guard key != _entriesKey else { return }
		// Wait for a pause in typing before searching.
		if key.search != _entriesKey?.search, !key.search.isEmpty {
			try? await Task.sleep(nanoseconds: 150_000_000)
			if Task.isCancelled { return }
		}
		let work = Task.detached(priority: .userInitiated) {
			Self._makeEntries(in: contexts, search: key.search, sort: key.sort)
		}
		let entries = await work.value
		if Task.isCancelled { return }
		let animates = _entriesKey != nil && _entriesKey?.sort != key.sort && entries.count < 500
		_entriesKey = key
		withAnimation(animates ? .snappy : nil) { _entries = entries }
	}

	struct EntriesKey: Equatable {
		let revision: Int
		let search: String
		let sort: SortOption
	}

	struct SourceRepositoryContext: Equatable {
		let sourceURL: URL?
		let repository: ASRepository

		static func == (lhs: SourceRepositoryContext, rhs: SourceRepositoryContext) -> Bool {
			lhs.sourceURL == rhs.sourceURL &&
			lhs.repository.id == rhs.repository.id &&
			lhs.repository.name == rhs.repository.name &&
			lhs.repository.apps.map { "\($0.currentUniqueId)|\($0.currentVersion ?? "")" } ==
			rhs.repository.apps.map { "\($0.currentUniqueId)|\($0.currentVersion ?? "")" }
		}
	}

	struct SourceAppRoute: Identifiable, Hashable {
		let sourceURL: URL?
		let source: ASRepository
		let app: ASRepository.App
		let id: String = UUID().uuidString
	}
}

extension SourceAppsView {
	struct AppEntry: Identifiable {
		let sourceURL: URL?
		let source: ASRepository
		let app: ASRepository.App
		let id: String

		init(sourceURL: URL?, source: ASRepository, app: ASRepository.App) {
			self.sourceURL = sourceURL
			self.source = source
			self.app = app
			self.id = "\(sourceURL?.absoluteString ?? source.id ?? "")|\(app.currentUniqueId)"
		}
	}

	private var _sortOption: SortOption { SortOption(rawValue: _sortRaw) ?? .default }

	nonisolated fileprivate static func _makeEntries(in contexts: [SourceRepositoryContext], search: String, sort: SortOption) -> [AppEntry] {
		let all = contexts.flatMap { context in
			context.repository.apps.map {
				AppEntry(sourceURL: context.sourceURL, source: context.repository, app: $0)
			}
		}
		let filtered = all.filter {
			search.isEmpty ||
			($0.app.id?.range(of: search, options: [.caseInsensitive, .diacriticInsensitive]) != nil) ||
			($0.app.name?.localizedCaseInsensitiveContains(search) ?? false) ||
			($0.app.description?.localizedCaseInsensitiveContains(search) ?? false) ||
			($0.app.subtitle?.localizedCaseInsensitiveContains(search) ?? false) ||
			($0.app.localizedDescription?.localizedCaseInsensitiveContains(search) ?? false)
		}
		switch sort {
		case .default:
			return filtered
		case .name:
			return filtered.sorted { ($0.app.name ?? "").localizedCaseInsensitiveCompare($1.app.name ?? "") == .orderedAscending }
		case .newest:
			return filtered.sorted { ($0.app.currentDate?.date ?? .distantPast) > ($1.app.currentDate?.date ?? .distantPast) }
		case .oldest:
			return filtered.sorted { ($0.app.currentDate?.date ?? .distantPast) < ($1.app.currentDate?.date ?? .distantPast) }
		}
	}

	@ViewBuilder
	fileprivate func _contextMenu(for entry: AppEntry) -> some View {
		Menu(.localized("Copy Download URLs"), systemImage: "list.bullet") {
			ForEach(_versionActions(for: entry.app), id: \.title) { item in
				Button(item.title, systemImage: "doc.on.doc") {
					UIPasteboard.general.string = item.url?.absoluteString
					ClipboardImport.markOwnCopy()
				}
			}
		}
		Menu(.localized("Previous Versions"), systemImage: "square.and.arrow.down.on.square") {
			ForEach(_versionActions(for: entry.app), id: \.title) { item in
				Button(item.title, systemImage: "arrow.down") {
					guard let url = item.url else { return }
					_ = DownloadManager.shared.startDownload(
						from: url,
						id: entry.app.currentUniqueId,
						sourceProvenance: SourceAppProvenance(
							sourceURL: entry.sourceURL,
							repository: entry.source,
							app: entry.app,
							version: item.version
						)
					)
				}
			}
		}
	}

	private struct _VersionAction {
		let title: String
		let version: ASRepository.App.Version?
		let url: URL?
	}

	private func _versionActions(for app: ASRepository.App) -> [_VersionAction] {
		if let versions = app.versions, !versions.isEmpty {
			return versions.map { _VersionAction(title: $0.version, version: $0, url: $0.downloadURL) }
		}
		return [_VersionAction(title: app.currentVersion ?? "", version: nil, url: app.currentDownloadUrl)]
	}
}

import SwiftUI

extension View {
	@ViewBuilder
	func navigationDestinationIfAvailable<Item: Identifiable & Hashable, Destination: View>(
		item: Binding<Item?>,
		@ViewBuilder destination: @escaping (Item) -> Destination
	) -> some View {
		if #available(iOS 17, *) {
			self.navigationDestination(item: item, destination: destination)
		} else {
			self.navigationDestination(
				isPresented: Binding(
					get: { item.wrappedValue != nil },
					set: { if !$0 { item.wrappedValue = nil } }
				)
			) {
				if let value = item.wrappedValue {
					destination(value)
				}
			}
		}
	}
}
