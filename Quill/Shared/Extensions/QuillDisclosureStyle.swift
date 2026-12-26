import SwiftUI

/// Disclosure groups with a grey chevron.
///
/// The body must stay a flat list of views, with no stack around the header and
/// content, so that in a `List` or `Form` each one is its own row. Wrapped in one
/// stack, opening the group resizes a single row and the header and everything
/// around it slides down and springs back.
struct QuillDisclosureStyle: DisclosureGroupStyle {
	func makeBody(configuration: Configuration) -> some View {
		Button {
			withAnimation(.snappy) { configuration.isExpanded.toggle() }
		} label: {
			HStack {
				configuration.label
					.foregroundStyle(.primary)
					.multilineTextAlignment(.leading)
				Spacer(minLength: 8)
				Image(systemName: "chevron.right")
					.font(.footnote.weight(.semibold))
					.foregroundStyle(Color(uiColor: .tertiaryLabel))
					.rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
			}
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)

		if configuration.isExpanded {
			configuration.content
				// Nested groups don't reliably inherit the style from the app root.
				.disclosureGroupStyle(QuillDisclosureStyle())
				.padding(.leading, 12)
		}
	}
}
