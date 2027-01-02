import CoreData
import AltSourceKit
import SwiftUI
import NimbleViews

struct SourcesView: View {
	@ObservedObject private var githubSources = GitHubSources.shared
	@ObservedObject private var pinned = PinnedSources.shared
	@StateObject var viewModel = SourcesViewModel.shared
	@State private var _isAddingPresenting = false
	@State private var _addingSourceLoading = false
	@State private var _searchText = ""
	@State private var _isEditing = false
	@State private var _selected: Set<NSManagedObjectID> = []
	@State private var _isConfirmingDelete = false
	@AppStorage("Quill.sourcesSort") private var _sortRaw = Sort.name.rawValue

	private enum Sort: String, CaseIterable {
		case name, newest, oldest
		var title: String {
			switch self {
			case .name: return .localized("Name")
			case .newest: return .localized("Newest First")
			case .oldest: return .localized("Oldest First")
			}
		}
		var icon: String {
			switch self {
			case .name: return "textformat"
			case .newest: return "arrow.down"
			case .oldest: return "arrow.up"
			}
		}
	}

	private var _sort: Sort { Sort(rawValue: _sortRaw) ?? .name }

	private var _filteredSources: [AltSource] {
		let filtered = _sources.filter {
			_searchText.isEmpty
			|| ($0.name?.localizedCaseInsensitiveContains(_searchText) ?? false)
			|| ($0.sourceURL?.absoluteString.localizedCaseInsensitiveContains(_searchText) ?? false)
		}
		let sorted: [AltSource]
		switch _sort {
		case .name:
			sorted = filtered.sorted { ($0.name ?? "").localizedCaseInsensitiveCompare($1.name ?? "") == .orderedAscending }
		case .newest:
			sorted = filtered.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
		case .oldest:
			sorted = filtered.sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
		}
		// Pinned first, each group in the chosen order.
		return sorted.filter { pinned.contains($0.sourceURL) } + sorted.filter { !pinned.contains($0.sourceURL) }
	}

	private var _filteredRepositories: [GitHubRepository] {
		githubSources.repositories.filter {
			_searchText.isEmpty || $0.slug.localizedCaseInsensitiveContains(_searchText)
		}
	}

	private struct _AppMatch: Identifiable {
		let source: AltSource
		let repository: ASRepository
		let app: ASRepository.App
		var id: String { "\(source.objectID.uriRepresentation().absoluteString)|\(app.currentUniqueId)" }
	}

	private var _matchingApps: [_AppMatch] {
		guard !_searchText.isEmpty else { return [] }
		var matches: [_AppMatch] = []
		for source in _sources {
			guard let repository = viewModel.sources[source] else { continue }
			for app in repository.apps where app.currentName.localizedCaseInsensitiveContains(_searchText) {
				matches.append(_AppMatch(source: source, repository: repository, app: app))
				// Stop at what's shown, so typing stays quick with very large sources.
				if matches.count == 50 { return matches }
			}
		}
		return matches
	}

	@FetchRequest(
		entity: AltSource.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \AltSource.name, ascending: true)],
		animation: .snappy
	) private var _sources: FetchedResults<AltSource>

	var body: some View {
		// Worked out once per redraw: rows read the counts.
		let repositories = _filteredRepositories
		let sources = _filteredSources
		let matches = _matchingApps
		return NBNavigationView(.localized("Sources")) {
			NBListAdaptable {
				if _searchText.isEmpty && !_isEditing && !(_sources.isEmpty && githubSources.repositories.isEmpty) {
					Section {
						NavigationLink {
							TweakStoreView()
						} label: {
							HStack(spacing: 18) {
								Image(systemName: "puzzlepiece.extension.fill")
									.font(.system(size: 28))
									.foregroundStyle(.white)
									.frame(width: 56, height: 56)
									.background(Color(.systemGray), in: RoundedRectangle(cornerRadius: 56 * .appIconCornerRatio, style: .continuous))
								NBTitleWithSubtitleView(
									title: .localized("Tweak Store"),
									subtitle: .localized("Get tweaks and add them to your apps")
								)
							}
						}
						.buttonStyle(.plain)
						.nbRowSeparators(index: 0, count: 1)
					}
				}
				if !repositories.isEmpty {
					NBSection(
						"GitHub",
						secondary: repositories.count.description
					) {
						ForEach(Array(repositories.enumerated()), id: \.element.id) { index, repository in
							NavigationLink {
								GitHubImportView(repository: repository)
							} label: {
								GitHubSourceCellView(repository: repository)
							}
							.buttonStyle(.plain)
							.nbRowSeparators(index: index, count: repositories.count)
						}
					}
				}
				if !sources.isEmpty {
					Section {
						NavigationLink {
							DiscoverView()
						} label: {
							HStack(spacing: 18) {
								Image(systemName: TabEnum.discover.icon)
									.font(.system(size: 28))
									.foregroundStyle(.white)
									.frame(width: 56, height: 56)
									.background(Color(.systemGray), in: RoundedRectangle(cornerRadius: 56 * .appIconCornerRatio, style: .continuous))
								NBTitleWithSubtitleView(
									title: .localized("Discover"),
									subtitle: .localized("New, updated and every category")
								)
							}
						}
						.buttonStyle(.plain)
						.nbRowSeparators(index: 0, count: 1)
					}

					NBSection(
						.localized("Repositories"),
						secondary: sources.count.description
					) {
						ForEach(Array(sources.enumerated()), id: \.element.objectID) { index, source in
							Group {
								if _isEditing {
									Button {
										if _selected.contains(source.objectID) { _selected.remove(source.objectID) }
										else { _selected.insert(source.objectID) }
									} label: {
										HStack(spacing: 12) {
											Image(systemName: _selected.contains(source.objectID) ? "checkmark.circle.fill" : "circle")
												.font(.title3)
												.foregroundStyle(_selected.contains(source.objectID) ? Color.accentColor : Color.secondary)
											SourcesCellView(source: source)
										}
									}
									.accessibilityAddTraits(_selected.contains(source.objectID) ? .isSelected : [])
								} else {
									NavigationLink {
										SourceAppsView(object: [source], viewModel: viewModel)
									} label: {
										SourcesCellView(source: source)
									}
								}
							}
							.buttonStyle(.plain)
							.nbRowSeparators(index: index, count: sources.count)
						}
					}
				}

				if !matches.isEmpty {
					NBSection("Apps", secondary: matches.count.description) {
						ForEach(Array(matches.enumerated()), id: \.element.id) { index, match in
							NavigationLink {
								SourceAppsDetailView(sourceURL: match.source.sourceURL, source: match.repository, app: match.app)
							} label: {
								FRIconCellView(
									title: match.app.currentName,
									subtitle: match.source.name ?? "",
									iconUrl: match.app.iconURL
								)
							}
							.buttonStyle(.plain)
							.nbRowSeparators(index: index, count: matches.count)
						}
					}
				}
			}
			.searchable(text: $_searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search sources and apps")
			.overlay {
				if sources.isEmpty && matches.isEmpty && repositories.isEmpty {
					QuillEmptyState(
							title: .localized("No Repositories"),
							systemImage: "globe.desk.fill",
							message: .localized("Get started by adding your first repository.")
						) {
							Button {
								_isAddingPresenting = true
							} label: {
								NBButton(.localized("Add Source"), style: .text)
							}
						}
				}
			}
			.toolbar {
				ToolbarItemGroup(placement: .topBarLeading) {
					EditDoneButton(isEditing: _isEditing) {
						withAnimation(.easeInOut(duration: 0.2)) {
							_isEditing.toggle()
							_selected.removeAll()
						}
					}
				}
				ToolbarItemGroup(placement: .topBarTrailing) {
					if _isEditing {
						Button {
							_isConfirmingDelete = true
						} label: {
							Image(systemName: "trash")
								.foregroundStyle(_selected.isEmpty ? Color.secondary : Color.red)
						}
						.disabled(_selected.isEmpty)
						.accessibilityLabel(String.localized("Delete"))
					} else {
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
						Button {
							_isAddingPresenting = true
						} label: {
							Image(systemName: "plus")
						}
						.accessibilityLabel(String.localized("Add Source"))
						.disabled(_addingSourceLoading)
					}
				}
			}
			.confirmationDialog(
				.localized("Delete selected sources?"),
				isPresented: $_isConfirmingDelete,
				titleVisibility: .visible
			) {
				Button(.localized("Delete"), role: .destructive) {
					for source in _sources where _selected.contains(source.objectID) {
						Storage.shared.deleteSource(for: source)
					}
					_selected.removeAll()
					_isEditing = false
				}
			}
			.refreshable {
				await viewModel.fetchSources(_sources, refresh: true)
				await githubSources.refreshDates(force: true)
			}
			.sheet(isPresented: $_isAddingPresenting) {
				SourcesAddView()
			}
		}
		.task(id: Array(_sources)) {
			await viewModel.fetchSources(_sources)
		}
		.task(id: githubSources.repositories) {
			await githubSources.refreshDates()
		}
	}
}
