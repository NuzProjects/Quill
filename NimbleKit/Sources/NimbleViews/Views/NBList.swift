import SwiftUI

public struct NBList<Content>: View where Content: View {
	public enum NBListType {
		case list
		case form
	}

	private var _title: String
	private var _mode: NavigationBarItem.TitleDisplayMode
	private var _type: NBListType
	private var _content: Content

	public init(
		_ title: String,
		displayMode: NavigationBarItem.TitleDisplayMode = .automatic,
		type: NBListType = .form,
		@ViewBuilder content: () -> Content
	) {
		self._title = title
		self._mode = displayMode
		self._type = type
		self._content = content()
	}

	public var body: some View {
		Group {
			switch _type {
			case .form:
				Form {
					_scrollingTitle
					_content
				}
			case .list:
				List {
					_scrollingTitle
					_content
				}
			}
		}
		.nbReadableWidth()
		.navigationTitle(_title)
		// The innermost display mode wins, so this has to be inline here or the system title stays too.
		.navigationBarTitleDisplayMode(_usesScrollingTitle ? .inline : _mode)
		.modifier(_TitleBar(title: _title, isScrolling: _usesScrollingTitle))
		.nbSoftTopEdge()
	}

	// NBList pages are pushed pages; see NBScrollingTitle.
	private var _usesScrollingTitle: Bool {
		_mode != .inline && NBScrollingTitle.isNeeded
	}

	@ViewBuilder
	private var _scrollingTitle: some View {
		if _usesScrollingTitle {
			Section {} header: {
				NBScrollingTitle(_title)
					.listRowInsets(EdgeInsets())
			}
		}
	}
}

private struct _TitleBar: ViewModifier {
	let title: String
	let isScrolling: Bool

	func body(content: Content) -> some View {
		if isScrolling {
			content.nbScrollingTitleBar(title)
		} else {
			content
		}
	}
}
