import SwiftUI
import CoreData
import AltSourceKit
import NimbleViews

/// Browse the apps of all your sources in one place: new, recently updated and by category.
struct DiscoverView: View {
	@ObservedObject private var viewModel = SourcesViewModel.shared
	@ObservedObject private var model = DiscoverModel.shared
	@ObservedObject private var githubSources = GitHubSources.shared
	@State private var _searchText = ""
	@State private var _results: [DiscoverCatalog.Entry] = []
	@State private var _route: DiscoverCatalog.Entry?
	@State private var _isAddingPresenting = false
	@State private var _hasFetched = false

	@FetchRequest(
		entity: AltSource.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \AltSource.name, ascending: true)],
		animation: .snappy
	) private var _sources: FetchedResults<AltSource>

	private static let previewCount = 5

	private var _repositories: [(url: URL?, repository: ASRepository)] {
		_sources.compactMap { source in
			viewModel.sources[source].map { (source.sourceURL, $0) }
		}
	}

	/// Changes whenever the apps on offer change, so the catalog knows to rebuild.
	private var _signature: Int {
		var hasher = Hasher()
		for (url, repository) in _repositories {
			hasher.combine(url)
			for app in repository.apps {
				hasher.combine(app.id)
				hasher.combine(app.currentVersion)
			}
		}
		return hasher.finalize()
	}

	private var _matchingRepositories: [GitHubRepository] {
		githubSources.repositories.filter {
			_searchText.isEmpty || $0.slug.localizedCaseInsensitiveContains(_searchText)
		}
	}

	var body: some View {
		let catalog = model.catalog

		NBListAdaptable {
			if !_searchText.isEmpty {
				if !_results.isEmpty {
					NBSection(.localized("Apps"), secondary: _results.count.description) {
						DiscoverRows(entries: _results, route: $_route)
					}
				}
			} else {
				if !catalog.isEmpty {
					_section(.localized("New"), entries: catalog.new)
					_section(.localized("Recently Updated"), entries: catalog.updated)

					NBSection(.localized("Categories")) {
						ForEach(Array(catalog.categories.enumerated()), id: \.element.category) { index, group in
							NavigationLink {
								DiscoverListView(title: group.category.title, entries: group.apps)
							} label: {
								_row(group.category.title, systemImage: group.category.icon, count: group.apps.count)
							}
							.nbRowSeparators(index: index, count: catalog.categories.count)
						}
					}

					Section {
						NavigationLink {
							SourceAppsView(object: Array(_sources), titleOverride: .localized("All Apps"), viewModel: viewModel)
						} label: {
							_row(.localized("All Apps"), systemImage: "globe.desk", count: _repositories.reduce(0) { $0 + $1.repository.apps.count })
						}
						.nbRowSeparators(index: 0, count: 1)
					}
				}
			}

			if !_matchingRepositories.isEmpty {
				NBSection("GitHub") {
					ForEach(Array(_matchingRepositories.enumerated()), id: \.element.id) { index, repository in
						NavigationLink {
							GitHubImportView(repository: repository)
						} label: {
							GitHubSourceCellView(repository: repository)
						}
						.buttonStyle(.plain)
						.nbRowSeparators(index: index, count: _matchingRepositories.count)
					}
				}
			}
		}
		.navigationTitle(.localized("Discover"))
		.onLeavingTab(.discover) { _searchText = "" }
		.searchable(text: $_searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(.localized("Apps, developers and more")))
		.overlay { _overlay }
		.refreshable {
			await viewModel.fetchSources(_sources, refresh: true)
		}
		.navigationDestinationIfAvailable(item: $_route) { entry in
			SourceAppsDetailView(sourceURL: entry.sourceURL, source: entry.source, app: entry.app)
		}
		.sheet(isPresented: $_isAddingPresenting) {
			SourcesAddView()
		}
		.task(id: Array(_sources)) {
			await viewModel.fetchSources(_sources)
			_hasFetched = true
		}
		.task(id: _signature) {
			// Sources arrive one at a time, so let a burst settle before rebuilding a list already on screen.
			if !model.catalog.isEmpty {
				try? await Task.sleep(nanoseconds: 300_000_000)
				if Task.isCancelled { return }
			}
			await model.rebuild(_repositories)
			_search()
		}
		.onChange(of: _searchText) { _ in _search() }
	}

	private func _search() {
		_results = _searchText.isEmpty ? [] : model.catalog.results(for: _searchText)
	}

	@ViewBuilder
	private var _overlay: some View {
		if _sources.isEmpty {
			if githubSources.repositories.isEmpty {
				QuillEmptyState(
					title: .localized("Nothing to Discover Yet"),
					systemImage: "globe.desk",
					message: .localized("Add a source and its apps show up here.")
				) {
					Button {
						_isAddingPresenting = true
					} label: {
						NBButton(.localized("Add Source"), style: .text)
					}
				}
			}
		} else if !_searchText.isEmpty {
			if _results.isEmpty, _matchingRepositories.isEmpty {
				QuillEmptyState(
					title: .localized("No Results"),
					systemImage: "magnifyingglass",
					message: .localized("Try a different word.")
				) {}
			}
		} else if model.catalog.isEmpty {
			if _hasFetched, viewModel.isFinished, _repositories.isEmpty {
				QuillEmptyState(
					title: .localized("Couldn't Load Sources"),
					systemImage: "exclamationmark.icloud",
					message: .localized("Check your connection, then pull to refresh.")
				) {}
			} else {
				ProgressView()
			}
		}
	}

	@ViewBuilder
	private func _section(_ title: String, entries: [DiscoverCatalog.Entry]) -> some View {
		if !entries.isEmpty {
			NBSection(title, secondary: entries.count.description) {
				DiscoverRows(entries: Array(entries.prefix(Self.previewCount)), route: $_route)
				if entries.count > Self.previewCount {
					NavigationLink {
						DiscoverListView(title: title, entries: entries)
					} label: {
						Text(.localized("See All"))
							.foregroundStyle(Color.accentColor)
					}
				}
			}
		}
	}

	private func _row(_ title: String, systemImage: String, count: Int) -> some View {
		HStack(spacing: 14) {
			Image(systemName: systemImage)
				.foregroundStyle(Color.accentColor)
				.frame(width: 30)
			Text(title)
			Spacer()
			Text(count.description)
				.foregroundStyle(.secondary)
		}
		.padding(.vertical, 4)
	}
}

/// One category, or everything new or updated.
private struct DiscoverListView: View {
	let title: String
	let entries: [DiscoverCatalog.Entry]
	@AppStorage("Quill.discoverSort") private var _sortRaw = Sort.newest.rawValue
	@State private var _searchText = ""
	@State private var _route: DiscoverCatalog.Entry?

	private enum Sort: String, CaseIterable {
		case newest, name
		var title: String {
			switch self {
			case .newest: .localized("Newest First")
			case .name: .localized("Name")
			}
		}
		var icon: String {
			switch self {
			case .newest: "arrow.down"
			case .name: "textformat"
			}
		}
	}

	private var _shown: [DiscoverCatalog.Entry] {
		if !_searchText.isEmpty {
			var catalog = DiscoverCatalog()
			catalog.entries = entries
			return catalog.results(for: _searchText, limit: entries.count)
		}
		switch Sort(rawValue: _sortRaw) ?? .newest {
		case .newest:
			return entries.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
		case .name:
			return entries.sorted { $0.app.currentName.localizedCaseInsensitiveCompare($1.app.currentName) == .orderedAscending }
		}
	}

	var body: some View {
		let shown = _shown

		NBListAdaptable {
			DiscoverRows(entries: shown, route: $_route)
		}
		.navigationTitle(title)
		.searchable(text: $_searchText, placement: .platform())
		.toolbar {
			ToolbarItem(placement: .topBarTrailing) {
				Menu {
					Picker(selection: $_sortRaw.animation(.snappy)) {
						ForEach(Sort.allCases, id: \.self) { sort in
							Label(sort.title, systemImage: sort.icon).tag(sort.rawValue)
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
		.navigationDestinationIfAvailable(item: $_route) { entry in
			SourceAppsDetailView(sourceURL: entry.sourceURL, source: entry.source, app: entry.app)
		}
	}
}

private struct DiscoverRows: View {
	let entries: [DiscoverCatalog.Entry]
	@Binding var route: DiscoverCatalog.Entry?

	var body: some View {
		ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
			Button {
				route = entry
			} label: {
				VStack(alignment: .leading, spacing: 4) {
					SourceAppsCellView(sourceURL: entry.sourceURL, source: entry.source, app: entry.app)
					Text(_caption(entry))
						.font(.caption)
						.foregroundStyle(.secondary)
						.lineLimit(1)
				}
			}
			.buttonStyle(.plain)
			.nbRowSeparators(index: index, count: entries.count)
		}
	}

	private func _caption(_ entry: DiscoverCatalog.Entry) -> String {
		var parts = [entry.source.name ?? .localized("Unknown")]
		if entry.sourceCount > 1 {
			parts.append(String(format: .localized("in %ld sources"), entry.sourceCount))
		}
		if let date = entry.date {
			parts.append(date.formatted(date: .abbreviated, time: .omitted))
		}
		return parts.joined(separator: " • ")
	}
}

extension DiscoverCatalog.Entry: Hashable {
	static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
	func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
