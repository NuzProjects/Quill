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
		// NBList pages are pushed pages. On iOS 27, a large title on a pushed page vanishes as soon as
		// swipe back starts when the app is built with an iOS 26 SDK, so default to inline.
		displayMode: NavigationBarItem.TitleDisplayMode = .inline,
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
					_content
				}
			case .list:
				List {
					_content
				}
			}
		}
		.nbReadableWidth()
		.navigationTitle(_title)
		.navigationBarTitleDisplayMode(_mode)
		.nbSoftTopEdge()
	}
}
