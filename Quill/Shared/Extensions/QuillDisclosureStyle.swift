import SwiftUI

/// Disclosure groups with a grey chevron and a grouped-row background, so expanded
/// content never shows the black backdrop behind it.
struct QuillDisclosureStyle: DisclosureGroupStyle {
	func makeBody(configuration: Configuration) -> some View {
		VStack(spacing: 0) {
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
				VStack(alignment: .leading, spacing: 0) {
					configuration.content
						.padding(.top, 10)
						.padding(.leading, 12)
				}
				.frame(maxWidth: .infinity, alignment: .leading)
				.transition(.opacity)
			}
		}
		.background(Color(uiColor: .secondarySystemGroupedBackground))
	}
}
