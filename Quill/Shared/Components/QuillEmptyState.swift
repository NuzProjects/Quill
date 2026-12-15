import SwiftUI

/// Empty-state screen that works on iOS 16 (ContentUnavailableView is iOS 17+).
struct QuillEmptyState<Actions: View>: View {
	let title: String
	let systemImage: String
	let message: String
	@ViewBuilder var actions: () -> Actions

	var body: some View {
		VStack(spacing: 8) {
			Image(systemName: systemImage)
				.font(.system(size: 44))
				.foregroundStyle(.secondary)
				.padding(.bottom, 4)
			Text(title)
				.font(.title2.bold())
			Text(message)
				.font(.callout)
				.foregroundStyle(.secondary)
				.multilineTextAlignment(.center)
			actions()
				.padding(.top, 12)
		}
		.padding(24)
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.accessibilityElement(children: .contain)
	}
}
