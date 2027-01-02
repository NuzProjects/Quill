import SwiftUI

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
