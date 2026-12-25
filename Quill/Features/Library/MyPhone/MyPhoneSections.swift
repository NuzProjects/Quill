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

/// The switch at the top of the Library. It's the system's segmented control, which slides its
/// selection (in Liquid Glass on iOS 26) and can be dragged.
struct LibrarySectionPicker: View {
	@Binding var selection: LibrarySection

	var body: some View {
		Picker(String.localized("Show"), selection: $selection) {
			ForEach(LibrarySection.allCases, id: \.self) { section in
				Text(section.displayName).tag(section)
			}
		}
		.pickerStyle(.segmented)
		.labelsHidden()
		.modifier(FadeUnderBars())
	}
}

/// Fades a view out as it scrolls up under the navigation and search bars. A short list
/// stops with the switch right behind the search field, where it shows through the glass
/// and looks stuck.
private struct FadeUnderBars: ViewModifier {
	@State private var _opacity: CGFloat = 1

	func body(content: Content) -> some View {
		content
			.opacity(_opacity)
			.background(ScrollUnderProbe(opacity: $_opacity))
	}
}

/// Watches the scroll view around it and works out how visible the view in front should be.
private struct ScrollUnderProbe: UIViewRepresentable {
	@Binding var opacity: CGFloat

	func makeUIView(context: Context) -> ProbeView {
		ProbeView()
	}

	func updateUIView(_ view: ProbeView, context: Context) {
		view.onChange = { opacity = $0 }
	}

	final class ProbeView: UIView {
		var onChange: ((CGFloat) -> Void)?
		private var _observation: NSKeyValueObservation?
		private weak var _scrollView: UIScrollView?
		private var _opacity: CGFloat = 1

		override init(frame: CGRect) {
			super.init(frame: frame)
			isUserInteractionEnabled = false
		}

		required init?(coder: NSCoder) {
			fatalError("init(coder:) has not been implemented")
		}

		override func didMoveToWindow() {
			super.didMoveToWindow()
			_observation = nil
			guard window != nil else { return }

			var parent = superview
			while let view = parent, !(view is UIScrollView) {
				parent = view.superview
			}
			_scrollView = parent as? UIScrollView
			_observation = _scrollView?.observe(\.contentOffset) { [weak self] _, _ in
				self?._update()
			}
			_update()
		}

		override func layoutSubviews() {
			super.layoutSubviews()
			_update()
		}

		private func _update() {
			guard let scrollView = _scrollView, bounds.height > 0 else { return }
			// How far the top of this view is below the bottom of the bars.
			// Negative once it has gone under them.
			let gap = convert(bounds, to: scrollView).minY
				- (scrollView.contentOffset.y + scrollView.adjustedContentInset.top)
			// Gone by the time half of it is covered.
			let opacity = min(max(1 + gap / (bounds.height / 2), 0), 1)
			guard abs(opacity - _opacity) > 0.01 || (opacity != _opacity && (opacity == 0 || opacity == 1)) else { return }
			_opacity = opacity
			// The scroll can move during a SwiftUI update, where state can't be changed.
			DispatchQueue.main.async { [weak self] in
				guard let self else { return }
				self.onChange?(self._opacity)
			}
		}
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
