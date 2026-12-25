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

/// The switch at the top of the Library, pinned under the search field. It's the system's
/// segmented control, which slides its selection (in Liquid Glass on iOS 26) and can be dragged.
/// It stays in view while the list scrolls up, and comes down with the title and search field
/// when the list is pulled down. Hidden where Quill can't read the device.
struct LibrarySectionBar: ViewModifier {
	@Binding var selection: LibrarySection
	/// How far the list is pulled down past its top.
	@State private var _pull: CGFloat = 0
	@State private var _bars = BarHeight()

	/// The height of the bars with the large title showing. Kept outside SwiftUI state so
	/// noting it redraws nothing.
	private final class BarHeight {
		var expanded = CGFloat.infinity
		var measured: CGFloat = 0
	}

	func body(content: Content) -> some View {
		if !JITAvailability.isSupported {
			content
		} else if #available(iOS 26.0, *) {
			_following(content).safeAreaBar(edge: .top, spacing: 0) {
				_picker
					.glassEffect(.regular, in: .capsule)
					.modifier(_Placement(pull: _pull))
			}
		} else {
			_following(content).safeAreaInset(edge: .top, spacing: 0) {
				_picker
					.modifier(_Placement(pull: _pull))
					.background(.bar)
			}
		}
	}

	/// Older than iOS 18 there's no way to read the pull, so the switch holds still.
	@ViewBuilder
	private func _following(_ content: Content) -> some View {
		if #available(iOS 18.0, *) {
			content
				.onScrollGeometryChange(for: CGFloat.self) { geometry in
					// Measured against the tallest the bars get, not their height right now. While
					// the large title folds away that height and the scroll position change a frame
					// apart, and comparing the two made the switch jump on every frame.
					max(-geometry.contentOffset.y - _bars.expanded, 0)
				} action: { _, pull in
					_pull = pull
				}
				.onScrollPhaseChange { _, phase, context in
					// A finger coming down, before any pull or refresh has changed the height.
					guard phase == .tracking || phase == .interacting else { return }
					let height = context.geometry.contentInsets.top
					let isAtRest = context.geometry.contentOffset.y >= -height - 1
					if isAtRest, height > _bars.measured {
						_bars.measured = height
						_bars.expanded = height
					}
				}
		} else {
			content
		}
	}

	/// The same side margins as the search field, with room below for the blur to reach.
	private struct _Placement: ViewModifier {
		let pull: CGFloat

		func body(content: Content) -> some View {
			content
				.padding(.horizontal, 16)
				.padding(.top, 8)
				.padding(.bottom, 18)
				.offset(y: pull)
		}
	}

	private var _picker: some View {
		Picker(String.localized("Show"), selection: $selection) {
			ForEach(LibrarySection.allCases, id: \.self) { section in
				Text(section.displayName).tag(section)
			}
		}
		.pickerStyle(.segmented)
		.labelsHidden()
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
				Section {
					Text(error)
						.foregroundStyle(.secondary)
					Button(.localized("Try Again"), systemImage: "arrow.clockwise") {
						Task { await model.load() }
					}
					Button(.localized("Import Pairing File"), systemImage: "square.and.arrow.down") {
						model.isImportingPairing = true
					}
					DeviceVPNButton()
				} footer: {
					Text(.localized("My iPhone needs a pairing file and a VPN (WireGuard or LocalDevVPN), the same as idevice installs."))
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
				} footer: {
					Text(.localized("The sideloaded apps on this iPhone, and when each one stops opening. Swipe an app to delete it."))
				}

				if search.isEmpty, !model.unused.isEmpty {
					Section {
						Button(role: .destructive) {
							model.isConfirmingProfiles = true
						} label: {
							Label(String(format: .localized("Remove Unused Profiles (%lld)"), model.unused.count), systemImage: "doc.badge.gearshape")
						}
						.disabled(model.isWorking)
					} footer: {
						Text(.localized("Provisioning profiles that have expired or don't match any installed app. Your apps and their data aren't touched."))
					}
				}
			} else if model.isLoading {
				Section {
					ProgressView()
						.frame(maxWidth: .infinity)
				}
				.listRowBackground(Color.clear)
			}
		}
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
				Text([app.version, app.bundleID].compactMap { $0 }.joined(separator: " • "))
					.font(.footnote)
					.foregroundStyle(.secondary)
					.lineLimit(1)
					.truncationMode(.middle)
			}
			.frame(maxWidth: .infinity, alignment: .leading)

			if let expiration = model.expirations[app.bundleID] {
				FRExpirationPillView(title: "", revoked: false, expiration: expiration.expirationInfo())
			}
		}
		.accessibilityElement(children: .combine)
		.swipeActions(edge: .trailing, allowsFullSwipe: false) {
			if !isQuill {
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

	func body(content: Content) -> some View {
		content
		.task(id: isShowing) {
			if isShowing { await model.load() }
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
			Text(model.unused.map(\.name).prefix(8).joined(separator: "\n"))
		}
		.alert(.localized("Something Went Wrong"), isPresented: Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(model.failure ?? "")
		}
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
