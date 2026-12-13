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
	@State private var _isCheckingPresenting = false
	@State private var _isCreatorPresenting = false

	private var _filteredSources: [AltSource] {
		_sources.filter {
			_searchText.isEmpty
			|| ($0.name?.localizedCaseInsensitiveContains(_searchText) ?? false)
			|| ($0.sourceURL?.absoluteString.localizedCaseInsensitiveContains(_searchText) ?? false)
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
							NavigationLink {
								SourceAppsView(object: [source], viewModel: viewModel)
							} label: {
								SourcesCellView(source: source)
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
				ToolbarItem(placement: .topBarLeading) {
					Menu {
						Button(.localized("Check Sources"), systemImage: "stethoscope") { _isCheckingPresenting = true }
							.disabled(_sources.isEmpty)
						Button(.localized("Make a Source"), systemImage: "hammer") { _isCreatorPresenting = true }
					} label: {
						Image(systemName: "wrench.fill")
					}
					.accessibilityLabel(Text(.localized("Source Tools")))
				}
				NBToolbarButton(
					systemImage: "plus",
					style: .icon,
					placement: .topBarTrailing,
					isDisabled: _addingSourceLoading
				) {
					_isAddingPresenting = true
				}
			}
			.refreshable {
				await viewModel.fetchSources(_sources, refresh: true)
				await githubSources.refreshDates(force: true)
			}
			.sheet(isPresented: $_isAddingPresenting) {
				SourcesAddView()
			}
			.navigationDestination(isPresented: $_isCheckingPresenting) { SourceHealthView() }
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
