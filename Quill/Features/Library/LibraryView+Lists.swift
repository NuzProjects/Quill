import NimbleViews
import SwiftUI

/// The list and the grid.
extension LibraryView {
	private func _showsSigned(_ apps: [Signed]) -> Bool {
		!apps.isEmpty && (_selectedScope == .all || _selectedScope == .signed)
	}

	private var _showsCertificateWarnings: Bool {
		_searchText.isEmpty && !_signedApps.isEmpty && _selectedScope != .imported
	}

	private func _showsImported(_ apps: [Imported]) -> Bool {
		!apps.isEmpty && (_selectedScope == .all || _selectedScope == .imported)
	}

	private func _cell(_ app: AppInfoPresentable, grid: Bool) -> some View {
		LibraryCellView(
			app: app,
			isGrid: grid,
			selectedInfoAppPresenting: $_selectedInfoAppPresenting,
			selectedSigningAppPresenting: $_selectedSigningAppPresenting,
			selectedInstallAppPresenting: $_selectedInstallAppPresenting,
			selectedLiveContainerAppPresenting: $_selectedLiveContainerAppPresenting,
			selectedAppUUIDs: $_selectedAppUUIDs
		)
		.compatMatchedTransitionSource(id: app.uuid ?? "", ns: _namespace)
	}

	var _fade: FadeSwitch {
		FadeSwitch(isLeaving: _shown != _section, arrivedAt: _switchedAt)
	}

	@ViewBuilder
	func _listContent() -> some View {
		// Filtered and sorted once here: rows read the count, so doing it per row made big libraries crawl.
		let signed = _filteredSignedApps
		let imported = _filteredImportedApps
		NBListAdaptable {
			// Everything is one section, so the switch can be its header and stay pinned.
			if JITAvailability.isSupported {
				Section {
					_rows(signed: signed, imported: imported)
				} header: {
					LibrarySectionHeader(selection: $_section)
				}
			} else {
				_rows(signed: signed, imported: imported)
			}
		}
		.environment(\.nbFlatSections, true)
		.modifier(MyPhoneDialogs(model: _phone, isShowing: _shown == .phone))
	}

	@ViewBuilder
	private func _rows(signed: [Signed], imported: [Imported]) -> some View {
		if _shown == .phone {
			MyPhoneSections(model: _phone, search: _searchText)
				.modifier(_fade)
		} else {
			if _showsCertificateWarnings {
				CertificateWarnings { problem in
					CertificateWarningCard(problem: problem)
						// Its sheet has sections of its own.
						.environment(\.nbFlatSections, false)
						.listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
						.listRowBackground(Color.clear)
						.listRowSeparator(.hidden)
				}
				.modifier(_fade)
				ExpiringAppsWarning(apps: Array(_signedApps)) { problem in
					ExpiringAppsCard(problem: problem)
						.listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
						.listRowBackground(Color.clear)
						.listRowSeparator(.hidden)
				}
				.modifier(_fade)
			}
			if _showsSigned(signed) {
				NBSection(.localized("Signed"), secondary: signed.count.description) {
					ForEach(Array(signed.enumerated()), id: \.element.uuid) { index, app in
						_cell(app, grid: false)
							.nbRowSeparators(index: index, count: signed.count)
					}
				}
				.modifier(_fade)
			}
			if _showsImported(imported) {
				NBSection(.localized("Imported"), secondary: imported.count.description) {
					ForEach(Array(imported.enumerated()), id: \.element.uuid) { index, app in
						_cell(app, grid: false)
							.nbRowSeparators(index: index, count: imported.count)
					}
				}
				.modifier(_fade)
			}
		}
	}

	@ViewBuilder
	func _gridContent() -> some View {
		let columns = [GridItem(.adaptive(minimum: 92, maximum: 120), spacing: 12, alignment: .top)]
		let signed = _filteredSignedApps
		let imported = _filteredImportedApps
		ScrollView {
			LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
				Section {
					VStack(alignment: .leading, spacing: 24) {
						if _showsCertificateWarnings {
							CertificateWarnings { CertificateWarningCard(problem: $0) }
							ExpiringAppsWarning(apps: Array(_signedApps)) { ExpiringAppsCard(problem: $0) }
						}
						if _showsSigned(signed) {
							_gridHeader(.localized("Signed"), count: signed.count)
							LazyVGrid(columns: columns, spacing: 20) {
								ForEach(signed, id: \.uuid) { _cell($0, grid: true) }
							}
						}
						if _showsImported(imported) {
							_gridHeader(.localized("Imported"), count: imported.count)
							LazyVGrid(columns: columns, spacing: 20) {
								ForEach(imported, id: \.uuid) { _cell($0, grid: true) }
							}
						}
					}
					.modifier(_fade)
					.padding(.horizontal)
				} header: {
					if JITAvailability.isSupported {
						LibrarySectionHeader(selection: $_section)
					}
				}
			}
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
}
