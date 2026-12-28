import SwiftUI
import NimbleViews
import IDeviceSwift

/// Whether the Library tab is showing Quill's own apps or what's installed on the phone.
enum LibrarySection: CaseIterable {
	case library
	case phone

	var displayName: String {
		switch self {
		case .library: return .localized("Library")
		case .phone: return .localized("My iPhone")
		}
	}
}

/// The switch at the top of the Library, as the list's pinned section header. The system
/// keeps it under the search field while the list scrolls, and it comes down with the title
/// when the list is pulled. Nothing here reads or moves with the scroll position, which is
/// what made earlier versions shake.
struct LibrarySectionHeader: View {
	@Binding var selection: LibrarySection
	@Environment(\.libraryIsScrolled) private var _isScrolled

	var body: some View {
		_picker
			.padding(.horizontal, 16)
			.padding(.top, 6)
			.padding(.bottom, 12)
			.frame(maxWidth: .infinity)
			.background { _blur }
			.textCase(nil)
			.listRowInsets(EdgeInsets())
	}

	/// The system's segmented control, which slides its selection (in Liquid Glass on iOS 26)
	/// and can be dragged.
	private var _picker: some View {
		Picker(String.localized("Show"), selection: $selection) {
			ForEach(LibrarySection.allCases, id: \.self) { section in
				Text(section.displayName).tag(section)
			}
		}
		.pickerStyle(.segmented)
		.labelsHidden()
	}

	/// iOS 26 gives a pinned header no background, so rows would show straight through.
	/// This is one blur that starts above the top of the screen, so it runs on behind the bar
	/// and search field without an edge, and fades out just below the switch. The bar and
	/// search field draw on top of it. Only shown once scrolled.
	@ViewBuilder
	private var _blur: some View {
		if #available(iOS 26.0, *) {
			Rectangle()
				.fill(.ultraThinMaterial)
				// Dimmed like the system's own edge blur, so icon colors don't smear across.
				.overlay(Color(uiColor: .systemBackground).opacity(0.65))
				.mask {
					VStack(spacing: 0) {
						Color.black
						LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
							.frame(height: 34)
					}
				}
				.padding(.top, -240)
				.padding(.bottom, -18)
				.opacity(_isScrolled ? 1 : 0)
				.animation(.easeOut(duration: 0.15), value: _isScrolled)
				.allowsHitTesting(false)
		} else {
			Color(uiColor: .systemBackground)
		}
	}
}

/// Notes whether the list has moved from its top, for the header's blur. It only changes
/// what the blur looks like, never the layout.
struct LibraryScrollWatcher: ViewModifier {
	@State private var _isScrolled = false

	func body(content: Content) -> some View {
		if #available(iOS 18.0, *) {
			content
				.onScrollGeometryChange(for: Bool.self) { geometry in
					geometry.contentOffset.y + geometry.contentInsets.top > 4
				} action: { _, isScrolled in
					_isScrolled = isScrolled
				}
				.environment(\.libraryIsScrolled, _isScrolled)
		} else {
			content
		}
	}
}

private struct LibraryIsScrolledKey: EnvironmentKey {
	static let defaultValue = false
}

private extension EnvironmentValues {
	var libraryIsScrolled: Bool {
		get { self[LibraryIsScrolledKey.self] }
		set { self[LibraryIsScrolledKey.self] = newValue }
	}
}

/// Fades content out as the switch leaves it and in as the switch brings it up, without
/// moving it. Rows that appear later, from scrolling or loading, show at once.
struct FadeSwitch: ViewModifier {
	let isLeaving: Bool
	/// When the content now on screen was brought up.
	let arrivedAt: Date
	@State private var _isShown = false

	func body(content: Content) -> some View {
		content
			.opacity(!isLeaving && (_isShown || Date().timeIntervalSince(arrivedAt) > 0.3) ? 1 : 0)
			.animation(.easeOut(duration: 0.12), value: isLeaving)
			.onAppear {
				withAnimation(.easeIn(duration: 0.18)) { _isShown = true }
			}
	}
}

/// The list rows of the My iPhone screen.
struct MyPhoneSections: View {
	@ObservedObject var model: MyPhoneModel
	let search: String

	private var _apps: [DeviceAppRules.App] {
		search.isEmpty ? model.apps : model.apps.filter { $0.name.localizedCaseInsensitiveContains(search) }
	}

	var body: some View {
		Group {
			if let error = model.loadError {
				if model.hasLoaded {
					// A reload failed; the list from before stays below.
					_footnote(error)
					if model.needsPairingAgain {
						Button(PairingHealth.actionTitle, systemImage: "iphone", action: _pair)
					} else {
						Button(.localized("Try Again"), systemImage: "arrow.clockwise") {
							Task { await model.load() }
						}
					}
				} else {
					_setup(error)
				}
			}

			if model.hasLoaded {
				NBSection(.localized("Installed"), secondary: _apps.count.description) {
					ForEach(_apps) { app in
						_row(app)
					}
					if _apps.isEmpty {
						Text(.localized("No sideloaded apps found."))
							.foregroundStyle(.secondary)
					}
				}

				if search.isEmpty, !model.unused.isEmpty {
					Button(role: .destructive) {
						model.isConfirmingProfiles = true
					} label: {
						Text(String(format: .localized("Remove Unused Profiles (%lld)"), model.unused.count))
							.frame(maxWidth: .infinity)
					}
					.buttonStyle(.bordered)
					.controlSize(.large)
					.disabled(model.isWorking)
					.listRowSeparator(.hidden)
					.listRowBackground(Color.clear)
				}
			}
		}
	}

	/// Shown until the phone has been read once: what's needed, one main thing to do, and at
	/// most one other.
	private func _setup(_ error: String) -> some View {
		QuillEmptyState(
			title: _setupTitle,
			systemImage: _setupImage,
			message: model.needsPairing
				? (OnDevicePairing.isSupported
					? .localized("See your apps and when they expire. No computer needed.")
					: .localized("See your apps and when they expire. You need a VPN and a pairing file, which takes a computer once before iOS 27."))
				: error
		) {
			VStack(spacing: 10) {
				Button {
					if model.needsPairing || model.needsPairingAgain {
						_pair()
					} else if _connectsLocalDevVPN {
						UIApplication.open("localdevvpn://enable?scheme=feather")
					} else {
						Task { await model.load() }
					}
				} label: {
					// No label icon: a list tints it, which vanishes on the fill.
					Group {
						if model.isLoading, !model.needsPairing, !model.needsPairingAgain, !_connectsLocalDevVPN {
							ProgressView()
						} else {
							Text(_mainTitle)
								.fontWeight(.semibold)
						}
					}
					.frame(maxWidth: .infinity)
				}
				.buttonStyle(.borderedProminent)

				// The VPN only comes up when it's the thing in the way, or before first setup.
				if (model.needsPairing || model.isVPNOff), !_connectsLocalDevVPN {
					_secondaryButton(.localized("Set Up WireGuard")) {
						model.isSettingUpVPN = true
					}
				} else if !model.needsPairing, !model.needsPairingAgain, !model.isVPNOff {
					Button(PairingHealth.actionTitle, action: _pair)
						.buttonStyle(.borderless)
						.font(.callout)
						.padding(.top, 4)
				}
			}
			.controlSize(.large)
			.frame(maxWidth: 320)
		}
		.padding(.top, 24)
		.listRowInsets(EdgeInsets())
		.listRowSeparator(.hidden)
		.listRowBackground(Color.clear)
	}

	private var _connectsLocalDevVPN: Bool {
		model.isVPNOff && VPNConnector.isLocalDevVPNInstalled && !LoopbackVPN.isEnabled
	}

	private func _pair() {
		if OnDevicePairing.isSupported {
			model.isPairing = true
		} else {
			model.isImportingPairing = true
		}
	}

	private var _setupTitle: String {
		if model.needsPairing { return .localized("Set Up My iPhone") }
		if model.needsPairingAgain { return .localized("Pair Your iPhone Again") }
		if model.isVPNMissing { return .localized("Turn On Your VPN") }
		if model.isOffWiFi { return .localized("Try on Wi-Fi") }
		return model.isVPNOff ? .localized("Turn On Your VPN") : .localized("Can't Read Your iPhone")
	}

	private var _setupImage: String {
		if model.needsPairing || model.needsPairingAgain { return "iphone" }
		if model.isOffWiFi, !model.isVPNMissing { return "wifi" }
		return model.isVPNOff ? "network" : "exclamationmark.triangle"
	}

	private var _mainTitle: String {
		if model.needsPairingAgain { return PairingHealth.actionTitle }
		if _connectsLocalDevVPN { return .localized("Connect to LocalDevVPN") }
		guard model.needsPairing else { return .localized("Try Again") }
		return OnDevicePairing.isSupported ? .localized("Pair This iPhone") : .localized("Import Pairing File")
	}

	private func _secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
		Button(action: action) {
			Text(title)
				.frame(maxWidth: .infinity)
		}
		.buttonStyle(.bordered)
	}

	private func _footnote(_ text: String) -> some View {
		Text(text)
			.font(.caption)
			.foregroundStyle(.secondary)
			.listRowSeparator(.hidden)
			.listRowBackground(Color.clear)
	}

	private func _row(_ app: DeviceAppRules.App) -> some View {
		let isQuill = app.bundleID == Bundle.main.bundleIdentifier
		return HStack(spacing: 12) {
			Group {
				if let data = model.icons[app.bundleID], let image = UIImage(data: data) {
					Image(uiImage: image)
						.resizable()
				} else {
					Image(systemName: "app.dashed")
						.resizable()
						.foregroundStyle(.secondary)
				}
			}
			.frame(width: 44, height: 44)
			.clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

			VStack(alignment: .leading, spacing: 2) {
				Text(app.name)
					.lineLimit(1)
				// The bundle ID is a long press away.
				if let version = app.version {
					Text(version)
						.font(.footnote)
						.foregroundStyle(.secondary)
						.lineLimit(1)
				}
			}
			.frame(maxWidth: .infinity, alignment: .leading)

			if let expiration = model.expirations[app.bundleID] {
				FRExpirationPillView(title: "", revoked: false, expiration: expiration.expirationInfo())
			}
		}
		.contentShape(Rectangle())
		.accessibilityElement(children: .combine)
		.swipeActions(edge: .trailing, allowsFullSwipe: false) {
			if !isQuill {
				// Not destructive: that would slide the row away before you've confirmed.
				Button(.localized("Delete"), systemImage: "trash") {
					model.appToDelete = app
				}
				.tint(.red)
			}
		}
		.contextMenu {
			Button(.localized("Copy Bundle ID"), systemImage: "doc.on.doc") {
				UIPasteboard.general.string = app.bundleID
			}
			if !isQuill {
				Button(.localized("Delete"), systemImage: "trash", role: .destructive) {
					model.appToDelete = app
				}
			}
		}
		.disabled(model.isWorking)
	}
}

/// Loading and the confirmations. These go on the list itself: on the rows' group, SwiftUI
/// would repeat them for every row.
struct MyPhoneDialogs: ViewModifier {
	@ObservedObject var model: MyPhoneModel
	let isShowing: Bool
	@Environment(\.scenePhase) private var _scenePhase

	func body(content: Content) -> some View {
		content
		.task(id: isShowing) {
			if isShowing { await model.load() }
		}
		// Turning the VPN on from Control Center can take a moment after you're back.
		.task(id: isShowing && model.isVPNMissing) {
			guard isShowing, model.isVPNMissing else { return }
			while !VPNConnector.isVPNOn() {
				do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
			}
			// Its own task: loading clears the flag, which cancels this one.
			Task { await model.load() }
		}
		// Coming back from WireGuard or Settings tries again by itself.
		.onChange(of: _scenePhase) { phase in
			if phase == .active, isShowing, model.loadError != nil {
				Task { await model.load() }
			}
		}
		.alert(
			String(format: .localized("Delete %@?"), model.appToDelete?.name ?? ""),
			isPresented: Binding(get: { model.appToDelete != nil }, set: { if !$0 { model.appToDelete = nil } }),
			presenting: model.appToDelete
		) { app in
			Button(.localized("Delete"), role: .destructive) {
				Task { await model.uninstall(app) }
			}
			Button(.localized("Cancel"), role: .cancel) {}
		} message: { _ in
			Text(.localized("This removes the app and all of its data from your iPhone. It can't be undone."))
		}
		.alert(.localized("Remove Unused Profiles?"), isPresented: $model.isConfirmingProfiles) {
			Button(.localized("Remove"), role: .destructive) {
				Task { await model.removeUnusedProfiles() }
			}
			Button(.localized("Cancel"), role: .cancel) {}
		} message: {
			Text(.localized("Your apps and their data aren't touched.") + "\n\n" + model.unused.map(\.name).prefix(8).joined(separator: "\n"))
		}
		.alert(.localized("Something Went Wrong"), isPresented: Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(model.failure ?? "")
		}
		.sheet(isPresented: $model.isSettingUpVPN, onDismiss: { Task { await model.load() } }) {
			NavigationView {
				WireGuardSetupView()
					.toolbar {
						// Not `role: .close`: declared out here, its dismiss belongs to the
						// Library, not this sheet, so the X did nothing.
						NBToolbarButton(systemImage: "xmark", placement: .topBarTrailing) {
							model.isSettingUpVPN = false
						}
					}
			}
			.navigationViewStyle(.stack)
		}
		.onDevicePairing(isPresented: $model.isPairing) { Task { await model.load() } }
		.sheet(isPresented: $model.isImportingPairing) {
			FileImporterRepresentableView(
				allowedContentTypes: [.xmlPropertyList, .plist, .mobiledevicepairing],
				onDocumentsPicked: { urls in
					guard let url = urls.first else { return }
					FR.movePairing(url)
					Task { await model.load() }
				}
			)
			.ignoresSafeArea()
		}
	}
}
