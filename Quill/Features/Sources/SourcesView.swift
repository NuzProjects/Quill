import CoreData
import AltSourceKit
import SwiftUI
import NimbleViews

struct SourcesView: View {
	@ObservedObject private var githubSources = GitHubSources.shared
	@StateObject var viewModel = SourcesViewModel.shared
	@State private var _isAddingPresenting = false
	@State private var _addingSourceLoading = false
	@State private var _searchText = ""
	@State private var _isCreatorPresenting = false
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
		switch _sort {
		case .name:
			return filtered.sorted { ($0.name ?? "").localizedCaseInsensitiveCompare($1.name ?? "") == .orderedAscending }
		case .newest:
			return filtered.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
		case .oldest:
			return filtered.sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
		}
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
		let matches = _sources.flatMap { source -> [_AppMatch] in
			guard let repository = viewModel.sources[source] else { return [] }
			return repository.apps
				.filter { $0.currentName.localizedCaseInsensitiveContains(_searchText) }
				.map { _AppMatch(source: source, repository: repository, app: $0) }
		}
		return Array(matches.prefix(50))
	}

	@FetchRequest(
		entity: AltSource.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \AltSource.name, ascending: true)],
		animation: .snappy
	) private var _sources: FetchedResults<AltSource>

	var body: some View {
		NBNavigationView(.localized("Sources")) {
			NBListAdaptable {
				if !_filteredRepositories.isEmpty {
					NBSection(
						"GitHub",
						secondary: _filteredRepositories.count.description
					) {
						ForEach(Array(_filteredRepositories.enumerated()), id: \.element.id) { index, repository in
							NavigationLink {
								GitHubImportView(repository: repository)
							} label: {
								GitHubSourceCellView(repository: repository)
							}
							.buttonStyle(.plain)
							.nbRowSeparators(index: index, count: _filteredRepositories.count)
						}
					}
				}
				if !_filteredSources.isEmpty {
					Section {
						NavigationLink {
							SourceAppsView(object: Array(_sources), viewModel: viewModel)
						} label: {
							HStack(spacing: 18) {
								Image("Repositories").appIconStyle()
								NBTitleWithSubtitleView(
									title: .localized("All Repositories"),
									subtitle: .localized("See all apps from your sources")
								)
							}
						}
						.buttonStyle(.plain)
						.nbRowSeparators(index: 0, count: 1)
					}

					NBSection(
						.localized("Repositories"),
						secondary: _filteredSources.count.description
					) {
						ForEach(Array(_filteredSources.enumerated()), id: \.element.objectID) { index, source in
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
								} else {
									NavigationLink {
										SourceAppsView(object: [source], viewModel: viewModel)
									} label: {
										SourcesCellView(source: source)
									}
								}
							}
							.buttonStyle(.plain)
							.nbRowSeparators(index: index, count: _filteredSources.count)
						}
					}
				}

				if !_matchingApps.isEmpty {
					NBSection("Apps", secondary: _matchingApps.count.description) {
						ForEach(Array(_matchingApps.enumerated()), id: \.element.id) { index, match in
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
							.nbRowSeparators(index: index, count: _matchingApps.count)
						}
					}
				}
			}
			.searchable(text: $_searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search sources and apps")
			.overlay {
				if _filteredSources.isEmpty && _matchingApps.isEmpty && _filteredRepositories.isEmpty {
					if #available(iOS 17, *) {
						ContentUnavailableView {
							Label(.localized("No Repositories"), systemImage: "globe.desk.fill")
						} description: {
							Text(.localized("Get started by adding your first repository."))
						} actions: {
							Button {
								_isAddingPresenting = true
							} label: {
								NBButton(.localized("Add Source"), style: .text)
							}
						}
					}
				}
			}
			.toolbar {
				ToolbarItemGroup(placement: .topBarLeading) {
					if !_isEditing {
						Button {
							_isCreatorPresenting = true
						} label: {
							Image(systemName: "wrench.fill")
						}
						.accessibilityLabel(Text(.localized("Make a Source")))
					}
					Button(_isEditing ? .localized("Done") : .localized("Edit")) {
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
			.navigationDestination(isPresented: $_isCreatorPresenting) { SourceCreatorView() }
		}
		.task(id: Array(_sources)) {
			await viewModel.fetchSources(_sources)
		}
		.task(id: githubSources.repositories) {
			await githubSources.refreshDates()
		}
	}
}
