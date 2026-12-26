import SwiftUI

public struct NBSection<Content, Footer>: View
	where 	Content: View,
	Footer: View
{
	private var _headerText: String
	private var _headerTextSecondary: String?
	private var _systemName: String?
	private var _content: Content
	private var _footer: Footer

	public init(_ headerText: String,
				secondary headerTextSecondary: String? = nil,
				systemName: String? = nil,
				@ViewBuilder content: () -> Content,
				@ViewBuilder footer: () -> Footer
	) {
		self._headerText = headerText
		self._headerTextSecondary = headerTextSecondary
		self._systemName = systemName
		self._content = content()
		self._footer = footer()
	}

	public init(_ headerText: String,
				secondary headerTextSecondary: String? = nil,
				systemName: String? = nil,
				@ViewBuilder content: () -> Content
	) where Footer == EmptyView {
		self._headerText = headerText
		self._headerTextSecondary = headerTextSecondary
		self._systemName = systemName
		self._content = content()
		self._footer = EmptyView()
	}

	@Environment(\.nbInlineSectionHeaders) private var _inlineHeaders

	@Environment(\.nbFlatSections) private var _isFlat

	public var body: some View {
		if _isFlat {
			_header
				.listRowSeparator(.hidden)
				.listRowBackground(Color.clear)
			// Off again inside, so sheets and pages opened from a row lay out as usual.
			_content
				.environment(\.nbFlatSections, false)
			if Footer.self != EmptyView.self {
				_footer
					.font(.caption)
					.foregroundColor(Color(uiColor: .secondaryLabel))
					.listRowSeparator(.hidden)
					.listRowBackground(Color.clear)
			}
		} else if _inlineHeaders {
			Section {
				_header
					.listRowSeparator(.hidden)
					.listRowBackground(Color.clear)
				_content
			} footer: {
				_footer
					.font(.caption)
					.foregroundColor(Color(uiColor: .secondaryLabel))
			}
		} else {
			Section(
				header: _header,
				footer: _footer
					.font(.caption)
					.foregroundColor(Color(uiColor: .secondaryLabel))
			) {
				_content
			}
			.headerProminence(.increased)
		}
	}

	private var _header: some View {
		HStack(alignment: .center, spacing: 4) {
			if let _systemName {
				Image(systemName: _systemName)
					.font(.system(size: 12))
					.offset(y: -2)
			}

			Text(_headerText)
				.fontWeight(.bold)
				.font(.title2)
				.foregroundStyle(.primary)

			Spacer()

			if let _headerTextSecondary {
				if #available(iOS 26.0, *) {
					_secondary(_headerTextSecondary).glassEffect()
				} else {
					_secondary(_headerTextSecondary)
				}
			}
		}
		.offset(y: 2)
	}

	private func _secondary(_ text: String) -> some View {
		Text(text)
			.font(.caption)
			.foregroundStyle(Color(uiColor: .secondaryLabel))
			.contentTransition(.numericText())
			.animation(.snappy, value: text)
			.padding(.horizontal, 8)
			.padding(.vertical, 4.4)
			.background(Color(uiColor: .quaternarySystemFill))
			.clipShape(Capsule())
	}
}

private struct NBInlineSectionHeadersKey: EnvironmentKey {
	static let defaultValue = false
}

private struct NBFlatSectionsKey: EnvironmentKey {
	static let defaultValue = false
}

public extension EnvironmentValues {
	/// For a list that is one section with a pinned header: `NBSection`s inside it become
	/// a header row and their rows, since sections can't nest.
	var nbFlatSections: Bool {
		get { self[NBFlatSectionsKey.self] }
		set { self[NBFlatSectionsKey.self] = newValue }
	}

	var nbInlineSectionHeaders: Bool {
		get { self[NBInlineSectionHeadersKey.self] }
		set { self[NBInlineSectionHeadersKey.self] = newValue }
	}
}
