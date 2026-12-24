import SwiftUI
import CoreData
import NimbleViews

struct LibraryView: View {
	@StateObject var downloadManager = DownloadManager.shared
	@StateObject var updateManager = UpdateManager.shared

	@State private var _selectedInfoAppPresenting: AnyApp?
	@State private var _selectedSigningAppPresenting: AnyApp?
	@State private var _selectedInstallAppPresenting: AnyApp?
	@State private var _isImportingPresenting = false
	@State private var _isGitHubPresenting = false
	@State private var _isDownloadingPresenting = false
	@State private var _alertDownloadString: String = ""
	@State private var _updateCheckRotation = 0.0
	@State private var _isUpdateCheckCompleteVisible = false

	@State private var _selectedAppUUIDs: Set<String> = []
	@State private var _editMode: EditMode = .inactive

	@State private var _searchText = ""
	@State private var _selectedScope: Scope = .all

	@State private var _section: LibrarySection = .library
	@StateObject private var _phone = MyPhoneModel()

	@Namespace private var _namespace

	@AppStorage("Quill.librarySort") private var _sort: Sort = .dateSigned
	@AppStorage("Quill.libraryLayout") private var _layout: Layout = .list

	private func filteredAndSortedApps<T>(from apps: FetchedResults<T>) -> [T] where T: NSManagedObject & AppInfoPresentable {
		let filtered = apps.filter {
			_searchText.isEmpty ||
				($0.name?.localizedCaseInsensitiveContains(_searchText) ?? false)
		}
		switch _sort {
		case .dateSigned:
			return filtered
		case .name:
			return filtered.sorted { ($0.name ?? "").localizedStandardCompare($1.name ?? "") == .orderedAscending }
		case .size:
			return filtered.sorted { Self._size(of: $0) > Self._size(of: $1) }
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

	private static func _size(of app: AppInfoPresentable) -> Double {
		guard let uuid = app.uuid else { return 0 }
		if let cached = _sizeCache[uuid] { return cached }
		guard let folder = Storage.shared.getUuidDirectory(for: app) else { return 0 }
		let size = SigningProgress.megabytes(of: folder)
		_sizeCache[uuid] = size
		return size
	}

	private static func _expiration(of app: AppInfoPresentable) -> Date? {
		(app as? Signed)?.certificate?.expiration
	}

	private var _filteredSignedApps: [Signed] {
		filteredAndSortedApps(from: _signedApps)
	}

	private var _filteredImportedApps: [Imported] {
		filteredAndSortedApps(from: _importedApps)
	}

	@FetchRequest(
		entity: Signed.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \Signed.date, ascending: false)],
		animation: .snappy
	) private var _signedApps: FetchedResults<Signed>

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
			Group {
				if _section == .phone {
					_phoneContent()
				} else if _layout == .grid {
					_gridContent()
				} else {
					_listContent()
				}
			}
			.searchable(text: $_searchText, placement: .platform())
			.refreshable {
				if _section == .phone {
					await _phone.load()
				} else {
					await _checkForUpdates()
				}
			}
			.compatSearchScopes($_selectedScope) {
				ForEach(_section == .phone ? [] : Scope.allCases, id: \.displayName) { scope in
					Text(scope.displayName).tag(scope)
				}
			}
			.scrollDismissesKeyboard(.interactively)
			.overlay {
				if
					_section == .library,
					_filteredSignedApps.isEmpty,
					_filteredImportedApps.isEmpty
				{
					QuillEmptyState(
							title: .localized("No Apps"),
							systemImage: "questionmark.app.fill",
							message: .localized("Get started by importing your first IPA file.")
						) {
							VStack(spacing: 10) {
								Button {
									_isImportingPresenting = true
								} label: {
									Label(.localized("Import from Files"), systemImage: "folder")
										.frame(maxWidth: .infinity)
								}
								.buttonStyle(.borderedProminent)
								Button {
									_isGitHubPresenting = true
								} label: {
									Label { Text("Import from GitHub") } icon: { Image("GitHubMark").renderingMode(.template) }
										.frame(maxWidth: .infinity)
								}
								.buttonStyle(.bordered)
								Button {
									_isDownloadingPresenting = true
								} label: {
									Label(.localized("Import from URL"), systemImage: "globe")
										.frame(maxWidth: .infinity)
								}
								.buttonStyle(.bordered)
							}
							.controlSize(.large)
							.frame(maxWidth: 300)
						}
				}
			}
			.toolbar {
				ToolbarItem(placement: .topBarLeading) {
					if _section == .library {
						EditDoneButton(isEditing: _editMode.isEditing) {
							withAnimation(.easeInOut(duration: 0.2)) {
								_editMode = _editMode.isEditing ? .inactive : .active
							}
						}
					}
				}

				ToolbarItemGroup(placement: .topBarTrailing) {
					if _section == .phone {
						EmptyView()
					} else if _editMode.isEditing {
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
					}
				}
			}
			.environment(\.editMode, $_editMode)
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
			.sheet(isPresented: $_isGitHubPresenting) { GitHubImportView() }
			.sheet(isPresented: $_isImportingPresenting) {
				FileImporterRepresentableView(
					allowedContentTypes:  [.ipa, .tipa],
					allowsMultipleSelection: true,
					onDocumentsPicked: { urls in
						guard !urls.isEmpty else { return }

						for url in urls {
							let id = "QuillManualDownload_\(UUID().uuidString)"
							let dl = downloadManager.startArchive(from: url, id: id)
							try? downloadManager.handlePachageFile(url: url, dl: dl)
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
						_ = downloadManager.startDownload(from: url, id: "QuillManualDownload_\(UUID().uuidString)")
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
			.onChange(of: updateManager.isChecking) { isChecking in
				_handleUpdateCheckStateChange(isChecking)
			}
		}
	}
}

extension LibraryView {
	private var _showsSigned: Bool {
		!_filteredSignedApps.isEmpty && (_selectedScope == .all || _selectedScope == .signed)
	}

	private var _showsCertificateWarnings: Bool {
		_searchText.isEmpty && !_signedApps.isEmpty && _selectedScope != .imported
	}

	/// Opens the install sheet for the next app a certificate re-sign produced.
	private func _installNextResigned() {
		Task { @MainActor in
			try? await Task.sleep(nanoseconds: 400_000_000)
			guard _selectedInstallAppPresenting == nil, let next = CertificateResigner.shared.nextInstall() else { return }
			_selectedInstallAppPresenting = AnyApp(base: next)
		}
	}

	private var _showsImported: Bool {
		!_filteredImportedApps.isEmpty && (_selectedScope == .all || _selectedScope == .imported)
	}

	private func _cell(_ app: AppInfoPresentable, grid: Bool) -> some View {
		LibraryCellView(
			app: app,
			isGrid: grid,
			selectedInfoAppPresenting: $_selectedInfoAppPresenting,
			selectedSigningAppPresenting: $_selectedSigningAppPresenting,
			selectedInstallAppPresenting: $_selectedInstallAppPresenting,
			selectedAppUUIDs: $_selectedAppUUIDs
		)
		.compatMatchedTransitionSource(id: app.uuid ?? "", ns: _namespace)
	}

	@ViewBuilder
	private func _sectionPickerRow() -> some View {
		if JITAvailability.isSupported {
			Section {
				LibrarySectionPicker(selection: $_section)
					.listRowInsets(EdgeInsets())
					.listRowBackground(Color.clear)
					.listRowSeparator(.hidden)
			}
		}
	}

	private func _phoneContent() -> some View {
		NBListAdaptable {
			_sectionPickerRow()
			MyPhoneSections(model: _phone, search: _searchText)
		}
		.modifier(MyPhoneDialogs(model: _phone))
	}

	@ViewBuilder
	private func _listContent() -> some View {
		NBListAdaptable {
			_sectionPickerRow()
			if _showsCertificateWarnings {
				CertificateWarnings { problem in
					Section {
						CertificateWarningCard(problem: problem)
							.listRowInsets(EdgeInsets())
							.listRowBackground(Color.clear)
							.listRowSeparator(.hidden)
					}
				}
			}
			if _showsSigned {
				NBSection(.localized("Signed"), secondary: _filteredSignedApps.count.description) {
					ForEach(Array(_filteredSignedApps.enumerated()), id: \.element.uuid) { index, app in
						_cell(app, grid: false)
							.nbRowSeparators(index: index, count: _filteredSignedApps.count)
					}
				}
			}
			if _showsImported {
				NBSection(.localized("Imported"), secondary: _filteredImportedApps.count.description) {
					ForEach(Array(_filteredImportedApps.enumerated()), id: \.element.uuid) { index, app in
						_cell(app, grid: false)
							.nbRowSeparators(index: index, count: _filteredImportedApps.count)
					}
				}
			}
		}
	}

	@ViewBuilder
	private func _gridContent() -> some View {
		let columns = [GridItem(.adaptive(minimum: 92, maximum: 120), spacing: 12, alignment: .top)]
		ScrollView {
			VStack(alignment: .leading, spacing: 24) {
				if JITAvailability.isSupported {
					LibrarySectionPicker(selection: $_section)
				}
				if _showsCertificateWarnings {
					CertificateWarnings { CertificateWarningCard(problem: $0) }
				}
				if _showsSigned {
					_gridHeader(.localized("Signed"), count: _filteredSignedApps.count)
					LazyVGrid(columns: columns, spacing: 20) {
						ForEach(_filteredSignedApps, id: \.uuid) { _cell($0, grid: true) }
					}
				}
				if _showsImported {
					_gridHeader(.localized("Imported"), count: _filteredImportedApps.count)
					LazyVGrid(columns: columns, spacing: 20) {
						ForEach(_filteredImportedApps, id: \.uuid) { _cell($0, grid: true) }
					}
				}
			}
			.padding(.horizontal)
			.padding(.bottom, 24)
		}
	}

	private func _gridHeader(_ title: String, count: Int) -> some View {
		HStack {
			Text(title)
				.font(.title2.bold())
			Spacer()
			Text(count.description)
				.font(.subheadline.weight(.semibold))
				.foregroundStyle(.secondary)
				.contentTransition(.numericText())
		}
		.padding(.top, 8)
		.accessibilityElement(children: .combine)
		.accessibilityAddTraits(.isHeader)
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
	private func _bulkDeleteSelectedApps() {
		let selectedApps = _getAllApps().filter { app in
			guard let uuid = app.uuid else { return false }
			return _selectedAppUUIDs.contains(uuid)
		}

		DeletedApps.shared.delete(selectedApps)

		_selectedAppUUIDs.removeAll()
	}

	private var _allVisibleSelected: Bool {
		let uuids = _getAllApps().compactMap { $0.uuid }
		return !uuids.isEmpty && uuids.allSatisfy { _selectedAppUUIDs.contains($0) }
	}

	private func _toggleSelectAll() {
		if _allVisibleSelected {
			_selectedAppUUIDs.removeAll()
		} else {
			_selectedAppUUIDs = Set(_getAllApps().compactMap { $0.uuid })
		}
	}

	private func _getAllApps() -> [AppInfoPresentable] {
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
		await updateManager.checkForUpdates(
			sources: Array(_sources),
			localApps: localApps
		)
	}

	private func _handleUpdateCheckStateChange(_ isChecking: Bool) {
		if isChecking {
			_isUpdateCheckCompleteVisible = false
			_updateCheckRotation = 0
			withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) {
				_updateCheckRotation = 360
			}
		} else {
			withAnimation(.none) {
				_updateCheckRotation = 0
			}

			_isUpdateCheckCompleteVisible = true
			Task { @MainActor in
				try? await Task.sleep(nanoseconds: 900_000_000)
				if !updateManager.isChecking {
					_isUpdateCheckCompleteVisible = false
				}
			}
		}
	}
}

extension LibraryView {
	enum Scope: CaseIterable {
		case all
		case signed
		case imported

		var displayName: String {
			switch self {
			case .all: return .localized("All")
			case .signed: return .localized("Signed")
			case .imported: return .localized("Imported")
			}
		}
	}
}

extension LibraryView {
	enum Layout: String, CaseIterable {
		case list
		case grid

		var displayName: String {
			switch self {
			case .list: return .localized("List")
			case .grid: return .localized("Grid")
			}
		}

		var icon: String {
			switch self {
			case .list: return "list.bullet"
			case .grid: return "square.grid.2x2"
			}
		}
	}
}

extension LibraryView {
	enum Sort: String, CaseIterable {
		case dateSigned
		case name
		case size
		case expiresSoonest

		var displayName: String {
			switch self {
			case .dateSigned: return .localized("Date Signed")
			case .name: return .localized("Name")
			case .size: return .localized("Size")
			case .expiresSoonest: return .localized("Expires Soonest")
			}
		}

		var icon: String {
			switch self {
			case .dateSigned: return "calendar"
			case .name: return "textformat"
			case .size: return "internaldrive"
			case .expiresSoonest: return "clock.badge.exclamationmark"
			}
		}
	}
}
