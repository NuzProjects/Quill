import SwiftUI
import NimbleViews

/// Saved tweaks and the sources they come from.
struct TweakStoreView: View {
	@ObservedObject private var _sources = TweakSources.shared
	@State private var _tweaks: [SavedTweak] = []
	@State private var _isImporting = false
	@State private var _isAddingSource = false
	@State private var _address = ""
	@State private var _isLoading = false
	@State private var _injecting: SavedTweak?

	var body: some View {
		NBList(.localized("Tweaks")) {
			NBSection(.localized("My Tweaks")) {
				ForEach(_tweaks) { tweak in
					_row(tweak)
				}
				Button(.localized("Import from Files"), systemImage: "folder") { _isImporting = true }
			} footer: {
				Text(.localized("Saved tweaks are added to an app again when you update it."))
			}

			NBSection(.localized("Tweak Sources")) {
				ForEach(_sources.sources) { source in
					NavigationLink {
						TweakSourceView(source: source)
					} label: {
						Label(source.name, systemImage: source.kind == .github ? "chevron.left.forwardslash.chevron.right" : "shippingbox")
							.lineLimit(1)
					}
					.swipeActions(edge: .trailing) {
						Button(role: .destructive) {
							_sources.remove(source)
						} label: {
							Label(.localized("Delete"), systemImage: "trash")
						}
					}
				}
				Button {
					_address = ""
					_isAddingSource = true
				} label: {
					HStack {
						Label(.localized("Add Tweak Source"), systemImage: "plus")
						if _isLoading {
							Spacer()
							ProgressView()
						}
					}
				}
				.disabled(_isLoading)
			} footer: {
				Text(.localized("Add a Cydia or Sileo repository, or a GitHub repository with tweaks in its releases. Only add sources you trust: a tweak runs inside the app you add it to."))
			}
		}
		.onAppear { _reload() }
		.task {
			// Look for newer versions of saved tweaks.
			let used = Set(TweakFiles.all().compactMap(\.sourceID))
			for source in _sources.sources where used.contains(source.id) {
				try? await _sources.load(source)
			}
		}
		.alert(.localized("Add Tweak Source"), isPresented: $_isAddingSource) {
			TextField("repo.example.com", text: $_address)
				.keyboardType(.URL)
				.textInputAutocapitalization(.never)
				.autocorrectionDisabled()
			Button(.localized("Cancel"), role: .cancel) {}
			Button(.localized("Add")) { _add() }
		}
		.sheet(isPresented: $_isImporting) {
			FileImporterRepresentableView(
				allowedContentTypes: [.dylib, .deb],
				allowsMultipleSelection: true,
				onDocumentsPicked: { urls in
					for url in urls {
						do { try TweakFiles.save(url) }
						catch { UIAlertController.showAlertWithOk(title: .localized("Couldn't Save That Tweak"), message: error.localizedDescription) }
					}
					_reload()
				}
			)
			.ignoresSafeArea()
		}
		.sheet(item: $_injecting) { tweak in
			TweakTargetView(tweak: tweak)
		}
	}

	@ViewBuilder
	private func _row(_ tweak: SavedTweak) -> some View {
		HStack {
			VStack(alignment: .leading, spacing: 2) {
				Text(tweak.name).lineLimit(1)
				Text([tweak.version, tweak.url.pathExtension.lowercased()].compactMap { $0 }.joined(separator: " · "))
					.font(.caption)
					.foregroundStyle(.secondary)
			}
			Spacer()
			if let (package, source) = _sources.update(for: tweak) {
				if _sources.busy.contains(source.id + "|" + package.id) {
					ProgressView()
				} else {
					Button(.localized("Update")) { _download(package, from: source) }
						.buttonStyle(.bordered)
				}
			}
			Button(.localized("Inject")) { _injecting = tweak }
				.buttonStyle(.borderedProminent)
		}
		.swipeActions(edge: .trailing) {
			Button(role: .destructive) {
				TweakFiles.delete(tweak)
				_reload()
			} label: {
				Label(.localized("Delete"), systemImage: "trash")
			}
		}
	}

	private func _reload() {
		withAnimation(.snappy) { _tweaks = TweakFiles.all() }
	}

	private func _add() {
		let address = _address
		_isLoading = true
		Task {
			defer { _isLoading = false }
			do { try await _sources.add(address) }
			catch { UIAlertController.showAlertWithOk(title: .localized("Couldn't Add Source"), message: error.localizedDescription) }
		}
	}

	private func _download(_ package: TweakPackage, from source: TweakSource) {
		Task {
			do { try await _sources.download(package, from: source) }
			catch { UIAlertController.showAlertWithOk(title: .localized("Couldn't Get That Tweak"), message: error.localizedDescription) }
			_reload()
		}
	}
}

/// What one source offers.
struct TweakSourceView: View {
	let source: TweakSource
	@ObservedObject private var _sources = TweakSources.shared
	@State private var _saved: [SavedTweak] = []
	@State private var _searchText = ""
	@State private var _error: String?

	private var _packages: [TweakPackage] {
		let all = _sources.packages[source.id] ?? []
		let matches = _searchText.isEmpty ? all : all.filter {
			$0.name.localizedCaseInsensitiveContains(_searchText)
			|| $0.id.localizedCaseInsensitiveContains(_searchText)
			|| $0.summary.localizedCaseInsensitiveContains(_searchText)
		}
		return Array(matches.prefix(200))
	}

	var body: some View {
		NBList(source.name) {
			if let _error {
				Text(_error).foregroundStyle(.secondary)
			} else if _sources.packages[source.id] == nil {
				HStack(spacing: 8) {
					ProgressView()
					Text(.localized("Loading…")).foregroundStyle(.secondary)
				}
			}
			ForEach(_packages) { package in
				_row(package)
			}
		}
		.searchable(text: $_searchText)
		.onAppear { _saved = TweakFiles.all() }
		.task { await _load() }
		.refreshable { await _load() }
	}

	@ViewBuilder
	private func _row(_ package: TweakPackage) -> some View {
		let saved = _saved.first { $0.sourceID == source.id && $0.packageID == package.id }
		HStack(alignment: .top) {
			VStack(alignment: .leading, spacing: 2) {
				Text(package.name)
				Text(package.version).font(.caption).foregroundStyle(.secondary)
				if !package.summary.isEmpty {
					Text(package.summary).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
				}
				if !package.needs.isEmpty {
					Text(String(format: .localized("Also needs: %@"), package.needs.joined(separator: ", ")))
						.font(.caption)
						.foregroundStyle(.orange)
				}
			}
			Spacer()
			if _sources.busy.contains(source.id + "|" + package.id) {
				ProgressView()
			} else if let saved, saved.version == package.version {
				Image(systemName: "checkmark.circle.fill")
					.foregroundStyle(.green)
					.accessibilityLabel(String.localized("Saved"))
			} else {
				Button(saved == nil ? String.localized("Get") : String.localized("Update")) { _get(package) }
					.buttonStyle(.bordered)
			}
		}
	}

	private func _load() async {
		do {
			try await _sources.load(source)
			_error = nil
		} catch is CancellationError {
		} catch {
			_error = error.localizedDescription
		}
	}

	private func _get(_ package: TweakPackage) {
		Task {
			do { try await _sources.download(package, from: source) }
			catch { UIAlertController.showAlertWithOk(title: .localized("Couldn't Get That Tweak"), message: error.localizedDescription) }
			_saved = TweakFiles.all()
		}
	}
}

/// Picks the Library app to inject a tweak into, then opens signing with the tweak already chosen.
struct TweakTargetView: View {
	@Environment(\.dismiss) private var dismiss
	let tweak: SavedTweak
	@State private var _apps: [AnyApp] = []
	@State private var _chosen: AnyApp?

	var body: some View {
		NBNavigationView(.localized("Choose an App"), displayMode: .inline) {
			List(_apps) { app in
				Button {
					_chosen = app
				} label: {
					HStack(spacing: 12) {
						FRAppIconView(app: app.base, size: 40)
						VStack(alignment: .leading) {
							Text(app.base.name ?? .localized("Unknown")).foregroundStyle(.primary)
							Text([app.base.version, app.base.isSigned ? .localized("Signed") : nil].compactMap { $0 }.joined(separator: " · "))
								.font(.caption)
								.foregroundStyle(.secondary)
						}
					}
				}
			}
			.overlay {
				if _apps.isEmpty {
					Text(.localized("Import an app in the Library first."))
						.foregroundStyle(.secondary)
						.padding()
				}
			}
			.toolbar { NBToolbarButton(role: .dismiss) }
		}
		.onAppear { _apps = GitHubReleases.shared.allApps().map { AnyApp(base: $0) } }
		.fullScreenCover(item: $_chosen, onDismiss: { dismiss() }) { app in
			SigningView(app: app.base, tweaks: [tweak.url])
		}
	}
}
