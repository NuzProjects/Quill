import NukeUI
import SwiftUI

extension TabbarView {
	/// iPad at full width: a sidebar that always stays open, like the original Feather one, plus Quill's
	/// GitHub sources, Library update badge and Navigator tabs.
	var _splitView: some View {
		NavigationSplitView(columnVisibility: $_splitVisibility) {
			List(selection: Binding<SidebarItem?>(
				get: { _sidebarSelection.wrappedValue },
				set: { if let new = $0 { _sidebarSelection.wrappedValue = new } }
			)) {
				Section {
					ForEach(navigator.tabs, id: \.self) { tab in
						Label(tab.title, systemImage: tab.icon)
							.badge(tab == .library ? _libraryUpdateCount : 0)
							.tag(SidebarItem.tab(tab))
					}
				}

				Section(String.localized("Sources")) {
					if !navigator.tabs.contains(.discover) {
						Label(String.localized("Discover"), systemImage: TabEnum.discover.icon)
							.tag(SidebarItem.discover)
					}

					Label(String.localized("All Repositories"), systemImage: "globe.desk")
						.tag(SidebarItem.allSources)

					ForEach(githubSources.repositories) { repository in
						_sidebarLabel(repository.name, iconURL: repository.avatarURL, fallback: Image("GitHubMark").renderingMode(.template))
							.tag(SidebarItem.github(repository.slug))
							.swipeActions {
								Button(String.localized("Delete"), systemImage: "trash", role: .destructive) {
									if _sidebarExtra == .github(repository.slug) { _sidebarExtra = nil }
									githubSources.remove(repository)
								}
							}
					}

					ForEach(_sources, id: \.objectID) { source in
						_sidebarLabel(source.name ?? .localized("Unknown"), iconURL: source.iconURL, fallback: Image(systemName: "app.dashed"))
							.tag(SidebarItem.source(source.objectID.uriRepresentation().absoluteString))
							.swipeActions {
								Button(String.localized("Delete"), systemImage: "trash", role: .destructive) {
									_sidebarExtra = nil
									Storage.shared.deleteSource(for: source)
								}
							}
					}

					Button {
						_isAddingSource = true
					} label: {
						Label(String.localized("Add Source"), systemImage: "plus")
					}
				}
			}
			.listStyle(.sidebar)
			.symbolVariant(.none)
			.navigationTitle("Quill")
			.navigationBarTitleDisplayMode(.large)
			.modifier(HideSidebarToggle())
			.navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 340)
		} detail: {
			_splitDetail
				.environment(\.managedObjectContext, Storage.shared.context)
		}
		.navigationSplitViewStyle(.balanced)
		.onChange(of: _splitVisibility) { visibility in
			if visibility != .all { _splitVisibility = .all }
		}
		.task {
			await githubSources.refreshDates()
		}
		.sheet(isPresented: $_isAddingSource) {
			SourcesAddView()
				.presentationDetents([.medium])
		}
	}

	/// The tabs stay alive once visited, so switching in the sidebar keeps each tab's
	/// navigation stack, scroll position and search, like the iPhone tab bar does.
	var _splitDetail: some View {
		let extra = _sidebarExtraView
		let showsTab = extra == nil
		return ZStack {
			ForEach(navigator.tabs.filter { _visitedTabs.contains($0) || $0 == selected }, id: \.self) { tab in
				let isShown = showsTab && tab == selected
				TabEnum.view(for: tab)
					.id(_tabResets[tab] ?? 0)
					.opacity(isShown ? 1 : 0)
					.allowsHitTesting(isShown)
					.accessibilityHidden(!isShown)
			}
			if let extra {
				extra
			}
		}
		.onAppear { _ = _visitedTabs.insert(selected) }
		.onChange(of: selected) { _ = _visitedTabs.insert($0) }
	}

	/// The view for a source picked under Sources, or `nil` when a main tab is picked
	/// (or the picked source was removed).
	var _sidebarExtraView: AnyView? {
		switch _sidebarExtra {
		case .none, .tab:
			return nil
		case .discover:
			return AnyView(NavigationStack {
				DiscoverView()
			})
		case .allSources:
			return AnyView(NavigationStack {
				SourceAppsView(object: Array(_sources), titleOverride: .localized("All Repositories"), viewModel: sourcesViewModel)
			})
		case .github(let slug):
			guard let repository = githubSources.repositories.first(where: { $0.slug == slug }) else { return nil }
			return AnyView(NavigationStack {
				GitHubImportView(repository: repository)
			}
			.id(slug))
		case .source(let id):
			guard let source = _sources.first(where: { $0.objectID.uriRepresentation().absoluteString == id }) else { return nil }
			return AnyView(NavigationStack {
				SourceAppsView(object: [source], viewModel: sourcesViewModel)
			}
			.id(id))
		}
	}

	func _sidebarLabel(_ title: String, iconURL: URL?, fallback: Image) -> some View {
		Label {
			Text(title)
		} icon: {
			Group {
				if let iconURL {
					LazyImage(url: iconURL) { state in
						if let image = state.image {
							image.resizable().scaledToFill()
						} else {
							fallback.resizable().scaledToFit().padding(3).foregroundStyle(.secondary)
						}
					}
				} else {
					fallback.resizable().scaledToFit().padding(3).foregroundStyle(.secondary)
				}
			}
			.frame(width: 24, height: 24)
			.clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
		}
	}
}

/// Removes the button that would hide the sidebar, so it stays open (iOS 17 and later).
private struct HideSidebarToggle: ViewModifier {
	func body(content: Content) -> some View {
		if #available(iOS 17, *) {
			content.toolbar(removing: .sidebarToggle)
		} else {
			content
		}
	}
}
