import SwiftUI

// On iOS 27, an app built with an iOS 26 SDK loses a pushed page's large title as soon as swipe back
// starts. There, pushed pages draw the large title themselves as the first thing in their scroll
// content, so it slides with the page, and the bar shows the small title once it has scrolled away.

/// The large title, to put first in a `Form`, `List` or lazy grid. Empty before iOS 27.
public struct NBScrollingTitle: View {
	private let _title: String

	public init(_ title: String) {
		self._title = title
	}

	public static var isNeeded: Bool {
		if #available(iOS 27.0, *) { true } else { false }
	}

	public var body: some View {
		Text(_title)
			.font(.largeTitle.bold())
			.foregroundStyle(Color.primary)
			.textCase(nil)
			.lineLimit(1)
			.minimumScaleFactor(0.7)
			.frame(maxWidth: .infinity, alignment: .leading)
			.accessibilityAddTraits(.isHeader)
	}
}

public extension View {
	/// Goes on the scroll view that holds an `NBScrollingTitle`, after `navigationTitle`.
	@ViewBuilder
	func nbScrollingTitleBar(_ title: String) -> some View {
		if #available(iOS 27.0, *) {
			modifier(_ScrollingTitleBar(title: title))
		} else {
			self
		}
	}
}

@available(iOS 27.0, *)
private struct _ScrollingTitleBar: ViewModifier {
	let title: String
	@State private var _isScrolledPast = false

	func body(content: Content) -> some View {
		content
			.navigationBarTitleDisplayMode(.inline)
			.onScrollGeometryChange(for: Bool.self) { geometry in
				geometry.contentOffset.y + geometry.contentInsets.top > 44
			} action: { _, isScrolledPast in
				withAnimation(.easeInOut(duration: 0.2)) { _isScrolledPast = isScrolledPast }
			}
			.toolbar {
				ToolbarItem(placement: .principal) {
					Text(title)
						.font(.headline)
						.opacity(_isScrolledPast ? 1 : 0)
						.accessibilityHidden(!_isScrolledPast)
				}
			}
	}
}
