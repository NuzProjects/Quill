import SwiftUI
import UIKit

struct TabbarView: View {
	@Environment(\.horizontalSizeClass) private var horizontalSizeClass
	@Environment(\.verticalSizeClass) private var verticalSizeClass
	@ObservedObject var navigator = NavigatorPreferences.shared
	/// Quill opens on Library, or on the first tab when Library is hidden.
	@State var selected: TabEnum = NavigatorPreferences.shared.tabs.contains(.library) ? .library : (NavigatorPreferences.shared.tabs.first ?? .settings)
	@ObservedObject private var updater = QuillUpdater.shared
	@ObservedObject private var router = NotificationRouter.shared
	@ObservedObject private var sourceUpdates = UpdateManager.shared
	@ObservedObject private var githubUpdates = GitHubReleases.shared
	@State private var installingFromPrompt = false
	@State private var promptedRelease: GitHubRelease?
	@State private var acceptedPrompt = false
	@State private var showWhatsNew = false
	@State private var showOnboarding = false
	@ObservedObject var githubSources = GitHubSources.shared
	@ObservedObject var sourcesViewModel = SourcesViewModel.shared
	@State var _sidebarExtra: SidebarItem?
	@State var _isAddingSource = false
	@State var _splitVisibility: NavigationSplitViewVisibility = .all
	@State var _visitedTabs: Set<TabEnum> = []
	/// Bumped for a tab when you leave it, so it is rebuilt at the top of its first page when you come back.
	@State var _tabResets: [TabEnum: Int] = [:]
	@State private var _previousTab: TabEnum?
	@FetchRequest(
		entity: AltSource.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \AltSource.name, ascending: true)],
		animation: .snappy
	) var _sources: FetchedResults<AltSource>

	/// What the iPad sidebar has selected: one of the main tabs, or a source row under Sources.
	enum SidebarItem: Hashable {
		case tab(TabEnum)
		case discover
		case allSources
		case source(String)
		case github(String)
	}

	var _sidebarSelection: Binding<SidebarItem> {
		Binding(
			get: { _sidebarExtra ?? .tab(selected) },
			set: { new in
				if case .tab(let tab) = new {
					_sidebarExtra = nil
					selected = tab
				} else {
					_sidebarExtra = new
				}
			}
		)
	}

	var _libraryUpdateCount: Int {
		Set(sourceUpdates.updates.keys).union(githubUpdates.updates.keys).count
	}

	/// Room for a sidebar: an iPad at full width, or a phone's large inner display (iPhone Duo).
	/// A big iPhone on its side is wide but short, so it keeps the tab bar.
	private var _showsSidebar: Bool {
		horizontalSizeClass == .regular && verticalSizeClass == .regular
	}

	/// Switches to a main tab, leaving any source picked in the sidebar.
	private func _show(_ tab: TabEnum) {
		_sidebarExtra = nil
		if navigator.tabs.contains(tab), selected != tab { selected = tab }
	}

	@ViewBuilder
	private var _classicTabView: some View {
		TabView(selection: $selected) {
			ForEach(navigator.tabs, id: \.self) { tab in
				TabEnum.view(for: tab)
					.id(_tabResets[tab] ?? 0)
					.environment(\.managedObjectContext, Storage.shared.context)
					.tabItem { Label(tab.title, systemImage: tab.icon) }
					.badge(tab == .library ? _libraryUpdateCount : 0)
					.tag(tab)
			}
		}
	}

	@ViewBuilder
	private var _tabView: some View {
		if _showsSidebar {
			_splitView
		} else {
			_classicTabView
		}
	}

	var body: some View {
		_tabView
		.progressPopup()
		// Load the sources at launch, so they are ready before Sources is first opened.
		.task(id: Array(_sources)) { await sourcesViewModel.fetchSources(_sources) }
		.onAppear { if _previousTab == nil { _previousTab = selected } }
		.onChange(of: selected) { _resetLeftTab(to: $0) }
		.background(TabLabelApplier(tabs: navigator.tabs, showLabels: navigator.showLabels))
		.overlay(alignment: .bottom) {
			VStack(spacing: 0) {
				ClipboardImportPill()
				OfflinePill()
			}
				// With the sidebar, nothing sits along the bottom edge.
				.frame(maxWidth: _showsSidebar ? 480 : .infinity)
				.padding(.bottom, _showsSidebar ? 20 : 58)
				.background(alignment: .bottom) {
					if let update = updater.signedUpdate {
						InstallPreviewView(
							app: update.base,
							inBackground: true,
							onClose: { updater.signedUpdate = nil },
							onProgress: { label, fraction in
								updater.installLabel = label
								updater.installFraction = fraction
							}
						)
						.id(update.id)
					}
				}
		}
		.onChange(of: router.openLibrary) { open in
			guard open else { return }
			router.openLibrary = false
			_show(.library)
		}
		.onChange(of: router.openSources) { open in
			guard open else { return }
			router.openSources = false
			_show(.sources)
		}
		.onChange(of: router.openApp?.id) { if $0 != nil { _show(.library) } }
		.onChange(of: router.importIPA) { if $0 { _show(.library) } }
		.onChange(of: router.signApp?.id) { if $0 != nil { _show(.library) } }
		.sheet(item: $router.certificate) { certificate in
			NavigationStack {
				CertificateOverviewDetailView(cert: certificate)
					.toolbar {
						ToolbarItem(placement: .confirmationAction) {
							Button(.localized("Done")) { router.certificate = nil }
						}
					}
			}
		}
		.onChange(of: navigator.tabs) { tabs in
			if !tabs.contains(selected) { selected = tabs.contains(.settings) ? .settings : (tabs.first ?? .settings) }
		}
		.task {
			if !UserDefaults.standard.bool(forKey: "Feather.serverMethodSemiLocal") {
				UserDefaults.standard.set(1, forKey: "Feather.serverMethod")
				UserDefaults.standard.set(true, forKey: "Feather.serverMethodSemiLocal")
			}
			SSLCertificateCheck.run()
			Storage.shared.checkAllRevocations()
			if Onboarding.shouldShow { showOnboarding = true; return }
			CertificateExpiry.refresh()
			if WhatsNew.shouldShow { showWhatsNew = true }
			else { await updater.checkOnLaunch() }
		}
		.fullScreenCover(isPresented: $showOnboarding, onDismiss: {
			Onboarding.markSeen()
			WhatsNew.markSeen()
			CertificateExpiry.refresh()
		}) {
			OnboardingView()
		}
		.sheet(isPresented: $showWhatsNew, onDismiss: { Task { await updater.checkOnLaunch() } }) {
			WhatsNewView()
				.presentationDetents([.medium, .large])
				.presentationDragIndicator(.visible)
		}
		.sheet(item: Binding(get: { updater.promptRelease }, set: { updater.promptRelease = $0 }), onDismiss: {
			if let release = promptedRelease, !acceptedPrompt { updater.skip(release) }
			if acceptedPrompt { _installPromptedUpdate() }
			promptedRelease = nil
			acceptedPrompt = false
		}) { release in
			UpdatePromptView(release: release, notes: updater.releaseNotes) {
				acceptedPrompt = true
				updater.promptRelease = nil
			} onLater: {
				updater.promptRelease = nil
			}
			.onAppear { promptedRelease = release }
			.presentationDetents([.medium, .large])
			.presentationDragIndicator(.visible)
		}
		.onChange(of: updater.phase) { phase in
			guard installingFromPrompt else { return }
			switch phase {
			case .failed(let message):
				installingFromPrompt = false
				UIAlertController.showAlertWithOk(title: "Update Failed", message: message)
			case .ready, .idle:
				installingFromPrompt = false
			default:
				break
			}
		}
	}
}

private extension TabbarView {
	func _installPromptedUpdate() {
		_sidebarExtra = nil
		if navigator.tabs.contains(.settings) {
			selected = .settings
			updater.openUpdatesPage = true
		} else {
			installingFromPrompt = true
		}
		updater.install()
	}
}

private extension TabbarView {
	private func _resetLeftTab(to new: TabEnum) {
		if let previous = _previousTab, previous != new { _tabResets[previous, default: 0] += 1 }
		_previousTab = new
	}
}
