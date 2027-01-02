import SwiftUI
import CoreData
import NimbleViews

struct LibraryView: View {
	@ObservedObject private var bulkSigner = BulkSigner.shared

	@State var _selectedInfoAppPresenting: AnyApp?
	@State var _selectedSigningAppPresenting: AnyApp?
	@State var _selectedInstallAppPresenting: AnyApp?
	@State var _selectedLiveContainerAppPresenting: AnyApp?
	@State private var _isImportingPresenting = false
	@State private var _isGitHubPresenting = false
	@State private var _isDownloadingPresenting = false
	@State private var _alertDownloadString: String = ""

	@State var _selectedAppUUIDs: Set<String> = []
	@State private var _editMode: EditMode = .inactive

	@State var _searchText = ""
	@State var _selectedScope: Scope = .all

	/// What the switch says.
	@State var _section: LibrarySection = .library
	/// What's on screen, which follows once the old content has faded out.
	@State var _shown: LibrarySection = .library
	@State var _switchedAt = Date.distantPast
	@StateObject var _phone = MyPhoneModel()

	@Namespace var _namespace

	@AppStorage("Quill.librarySort") private var _sort: Sort = .dateSigned
	@AppStorage("Quill.libraryLayout") private var _layout: Layout = .list

	private func _matchesSearch(_ app: some AppInfoPresentable) -> Bool {
		_searchText.isEmpty || app.name?.localizedCaseInsensitiveContains(_searchText) == true
	}

	private func filteredAndSortedApps<T>(from apps: FetchedResults<T>) -> [T] where T: NSManagedObject & AppInfoPresentable {
		let filtered = apps.filter(_matchesSearch)
		switch _sort {
		case .dateSigned:
			return filtered
		case .name:
			return filtered.sorted { ($0.name ?? "").localizedStandardCompare($1.name ?? "") == .orderedAscending }
		case .size:
			return filtered.sorted { _size(of: $0) > _size(of: $1) }
		case .expiresSoonest:
			return filtered.sorted {
				switch (Self._expiration(of: $0), Self._expiration(of: $1)) {
				case let (a?, b?): return a < b
				case (_?, nil): return true
				default: return false
				}
			}
		}
	}

	private static var _sizeCache: [String: Double] = [:]
	/// Sizes for "Sort by Size", filled in the background since each one walks the whole app.
	@State private var _sizes: [String: Double] = LibraryView._sizeCache

	private func _size(of app: AppInfoPresentable) -> Double {
		app.uuid.flatMap { _sizes[$0] } ?? 0
	}

	private var _sizeTaskID: [String] {
		guard _sort == .size else { return [] }
		return _signedApps.compactMap(\.uuid) + _importedApps.compactMap(\.uuid)
	}

	private func _measureSizes() async {
		guard _sort == .size else { return }
		let apps = _signedApps.map { $0 as AppInfoPresentable } + _importedApps.map { $0 as AppInfoPresentable }
		let missing = apps.compactMap { app -> (String, URL)? in
			guard
				let uuid = app.uuid,
				Self._sizeCache[uuid] == nil,
				let folder = Storage.shared.getUuidDirectory(for: app)
			else { return nil }
			return (uuid, folder)
		}
		if !missing.isEmpty {
			let measured = await Task.detached(priority: .userInitiated) {
				missing.reduce(into: [String: Double]()) { $0[$1.0] = SigningProgress.megabytes(of: $1.1) }
			}.value
			Self._sizeCache.merge(measured) { _, new in new }
		}
		withAnimation(.snappy) { _sizes = Self._sizeCache }
	}

	private static func _expiration(of app: AppInfoPresentable) -> Date? {
		(app as? Signed)?.certificate?.expiration
	}

	var _filteredSignedApps: [Signed] {
		filteredAndSortedApps(from: _signedApps)
	}

	var _filteredImportedApps: [Imported] {
		filteredAndSortedApps(from: _importedApps)
	}

	@FetchRequest(
		entity: Signed.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \Signed.date, ascending: false)],
		animation: .snappy
	) var _signedApps: FetchedResults<Signed>

	@FetchRequest(
		entity: Imported.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \Imported.date, ascending: false)],
		animation: .snappy
	) private var _importedApps: FetchedResults<Imported>

	@FetchRequest(
		entity: AltSource.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \AltSource.name, ascending: true)],
		animation: .snappy
	) private var _sources: FetchedResults<AltSource>

	var body: some View {
		NBNavigationView(.localized("Library")) {
			ZStack {
				// My iPhone and the list share one List, so the title stays where it is when you
				// change over.
				if _shown == .library, _layout == .grid {
					_gridContent()
				} else {
					_listContent()
				}
			}
			.modifier(LibraryScrollWatcher())
			.task(id: _section) { await _showSection() }
			.searchable(text: $_searchText, placement: .platform())
			.refreshable {
				if _shown == .phone {
					await _phone.load()
				} else {
					await _checkForUpdates()
				}
			}
			.compatSearchScopes($_selectedScope) {
				ForEach(_shown == .phone ? [] : Scope.allCases, id: \.displayName) { scope in
					Text(scope.displayName).tag(scope)
				}
			}
			.scrollDismissesKeyboard(.interactively)
			.overlay {
				// The first read of the phone, in the middle of the screen.
				if _shown == .phone, _phone.isLoading, !_phone.hasLoaded, _phone.loadError == nil {
					VStack(spacing: 12) {
						ProgressView()
							.controlSize(.large)
						if _phone.isOffWiFi {
							Text(.localized("If this keeps going, try Wi-Fi."))
								.font(.footnote)
								.foregroundStyle(.secondary)
						}
					}
				} else if
					_shown == .library,
					!_signedApps.contains(where: _matchesSearch),
					!_importedApps.contains(where: _matchesSearch)
				{
					LibraryEmptyState(
						isImporting: $_isImportingPresenting,
						isGitHubPresenting: $_isGitHubPresenting,
						isDownloading: $_isDownloadingPresenting
					)
					.modifier(_fade)
				}
			}
			.toolbar {
				ToolbarItem(placement: .topBarLeading) {
					if _shown == .library {
						EditDoneButton(isEditing: _editMode.isEditing) {
							withAnimation(.easeInOut(duration: 0.2)) {
								_editMode = _editMode.isEditing ? .inactive : .active
							}
						}
					}
				}

				ToolbarItemGroup(placement: .topBarTrailing) {
					if _shown == .phone {
						EmptyView()
					} else if _editMode.isEditing {
						Button {
							_signSelectedApps()
						} label: {
							Image(systemName: "signature")
						}
						.disabled(_selectedAppUUIDs.isEmpty || bulkSigner.isRunning)
						.accessibilityLabel(String.localized("Sign"))
						Button {
							_bulkDeleteSelectedApps()
						} label: {
							Image(systemName: "trash")
								.foregroundStyle(_selectedAppUUIDs.isEmpty ? Color.secondary : Color.red)
						}
						.disabled(_selectedAppUUIDs.isEmpty)
						.accessibilityLabel(String.localized("Delete"))
					} else {
						Menu {
							Picker(selection: $_sort.animation(.snappy)) {
								ForEach(Sort.allCases, id: \.self) { sort in
									Label(sort.displayName, systemImage: sort.icon).tag(sort)
								}
							} label: {
								Text(.localized("Sort By"))
							}
							Picker(selection: $_layout.animation(.snappy)) {
								ForEach(Layout.allCases, id: \.self) { layout in
									Label(layout.displayName, systemImage: layout.icon).tag(layout)
								}
							} label: {
								Text(.localized("View As"))
							}
						} label: {
							Image(systemName: "line.3.horizontal.decrease")
						}
						.accessibilityLabel(String.localized("Sort and View"))

						Menu {
							_importActions()
						} label: {
							Image(systemName: "plus")
						}
						.accessibilityLabel(String.localized("Import"))
					}
				}
			}
			.environment(\.editMode, $_editMode)
			.task(id: _sizeTaskID) { await _measureSizes() }
			.onDisappear {
				_editMode = .inactive
			}
			.sheet(item: $_selectedInfoAppPresenting) { app in
				LibraryInfoView(app: app.base)
			}
			.sheet(item: $_selectedInstallAppPresenting, onDismiss: _installNextResigned) { app in
				if app.otherDevice {
					OtherDeviceInstallView(app: app.base)
				} else {
					InstallPreviewView(app: app.base, isSharing: app.archive, forceShareSheet: app.share)
						.presentationDetents([.height(200)])
						.presentationDragIndicator(.visible)
				}
			}
			.fullScreenCover(item: $_selectedSigningAppPresenting) { app in
				SigningView(app: app.base, replacementUUID: app.replacementUUID, preferredIdentifier: app.preferredIdentifier)
					.compatNavigationTransition(id: app.base.uuid ?? "", ns: _namespace)
			}
			.sheet(item: $_selectedLiveContainerAppPresenting) { app in
				LiveContainerInfoView(app: app.base)
					.presentationDetents([.medium, .large])
					.presentationDragIndicator(.visible)
			}
			.sheet(isPresented: $_isGitHubPresenting) { GitHubImportView() }
			.sheet(isPresented: $_isImportingPresenting) {
				FileImporterRepresentableView(
					allowedContentTypes:  [.ipa, .tipa],
					allowsMultipleSelection: true,
					onDocumentsPicked: { urls in
						guard !urls.isEmpty else { return }

						for url in urls {
							let id = "QuillManualDownload_\(UUID().uuidString)"
							let download = DownloadManager.shared.startArchive(from: url, id: id)
							DownloadManager.shared.importPackage(at: url, for: download)
						}
					}
				)
				.ignoresSafeArea()
			}
			.alert(.localized("Import from URL"), isPresented: $_isDownloadingPresenting) {
				TextField(.localized("URL"), text: $_alertDownloadString)
					.textInputAutocapitalization(.never)
				Button(.localized("Cancel"), role: .cancel) {
					_alertDownloadString = ""
				}
				Button(.localized("OK")) {
					if let url = URL(string: _alertDownloadString) {
						_ = DownloadManager.shared.startDownload(from: url, id: "QuillManualDownload_\(UUID().uuidString)")
					}
				}
			}
			.onReceive(NotificationCenter.default.publisher(for: Notification.Name("Quill.installApp"))) { notification in
				if let latest = notification.object as? Signed ?? _signedApps.first {
					_selectedInstallAppPresenting = AnyApp(base: latest)
				}
			}
			.onReceive(NotificationCenter.default.publisher(for: Notification.Name("Quill.signApp"))) { notification in
				_selectedSigningAppPresenting = notification.object as? AnyApp
			}
			.onReceive(CertificateResigner.shared.$installQueue) { queue in
				if !queue.isEmpty { _installNextResigned() }
			}
			.onReceive(NotificationRouter.shared.$openApp) { app in
				guard let app else { return }
				_selectedInfoAppPresenting = app
				DispatchQueue.main.async { NotificationRouter.shared.openApp = nil }
			}
			.onReceive(NotificationRouter.shared.$importIPA) { importing in
				guard importing else { return }
				_isImportingPresenting = true
				DispatchQueue.main.async { NotificationRouter.shared.importIPA = false }
			}
			.onReceive(NotificationRouter.shared.$signApp) { app in
				guard let app else { return }
				_selectedSigningAppPresenting = app
				// Cleared on the next turn: @Published emits before it stores, so clearing here would be overwritten.
				DispatchQueue.main.async { NotificationRouter.shared.signApp = nil }
			}
			.onChange(of: _section) { _ in
				_editMode = .inactive
			}
			// Anything that opens a Library app has to land on the Library.
			.onReceive(NotificationRouter.shared.$openApp) { if $0 != nil { _section = .library } }
			.onReceive(NotificationRouter.shared.$importIPA) { if $0 { _section = .library } }
			.onReceive(NotificationRouter.shared.$signApp) { if $0 != nil { _section = .library } }
			.onChange(of: _editMode) { mode in
				if mode == .inactive {
					_selectedAppUUIDs.removeAll()
				}
			}
		}
	}
}

extension LibraryView {
	/// Opens the install sheet for the next app a certificate re-sign produced.
	private func _installNextResigned() {
		Task { @MainActor in
			try? await Task.sleep(nanoseconds: 400_000_000)
			guard _selectedInstallAppPresenting == nil, let next = CertificateResigner.shared.nextInstall() else { return }
			_selectedInstallAppPresenting = AnyApp(base: next)
		}
	}

	/// Lets the old screen fade out, then brings in the one that was picked. In grid view the
	/// two are different scroll views, so it also waits for the switch to finish sliding.
	private func _showSection() async {
		guard _shown != _section else { return }
		try? await Task.sleep(nanoseconds: _layout == .grid ? 250_000_000 : 120_000_000)
		guard !Task.isCancelled else { return }
		_switchedAt = Date()
		_shown = _section
	}

	@ViewBuilder
	private func _importActions() -> some View {
		Button { _isGitHubPresenting = true } label: { Label { Text("Import from GitHub") } icon: { Image("GitHubMark").renderingMode(.template) } }
		Button(.localized("Import from Files"), systemImage: "folder") {
			_isImportingPresenting = true
		}
		Button(.localized("Import from URL"), systemImage: "globe") {
			_isDownloadingPresenting = true
		}
	}
}

extension LibraryView {
	private func _signSelectedApps() {
		let apps = _selectedApps
		_editMode = .inactive
		BulkSigner.shared.confirm(apps)
	}

	private func _bulkDeleteSelectedApps() {
		DeletedApps.shared.delete(_selectedApps)
		_selectedAppUUIDs.removeAll()
	}

	private var _selectedApps: [AppInfoPresentable] {
		_visibleApps.filter { app in app.uuid.map(_selectedAppUUIDs.contains) ?? false }
	}

	private var _visibleApps: [AppInfoPresentable] {
		var allApps: [AppInfoPresentable] = []

		if _selectedScope == .all || _selectedScope == .signed {
			allApps.append(contentsOf: _filteredSignedApps)
		}

		if _selectedScope == .all || _selectedScope == .imported {
			allApps.append(contentsOf: _filteredImportedApps)
		}

		return allApps
	}

	private func _checkForUpdates() async {
		await GitHubReleases.shared.check(force: true)
		let localApps = _signedApps.map { $0 as AppInfoPresentable } + _importedApps.map { $0 as AppInfoPresentable }
		await UpdateManager.shared.checkForUpdates(
			sources: Array(_sources),
			localApps: localApps
		)
	}
}
