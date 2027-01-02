import SwiftUI

/// A numbered instruction, for the pairing and WireGuard screens.
struct SetupStepRow: View {
	let number: Int
	let text: String

	init(_ number: Int, _ text: String) {
		self.number = number
		self.text = text
	}

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: 10) {
			Text(verbatim: "\(number).")
				.foregroundStyle(.secondary)
			Text(text)
				.fixedSize(horizontal: false, vertical: true)
		}
		.font(.callout)
	}
}

/// The label of a button as wide as the steps above it.
struct SetupButtonLabel: View {
	let title: String

	init(_ title: String) {
		self.title = title
	}

	var body: some View {
		Text(title)
			.fontWeight(.semibold)
			.frame(maxWidth: .infinity)
	}
}
