import SwiftUI

/// Toolbar button that reads "Edit" normally and becomes an accent-colored Liquid Glass checkmark while editing.
struct EditDoneButton: View {
	let isEditing: Bool
	let action: () -> Void

	var body: some View {
		if isEditing {
			if #available(iOS 26, *) {
				Button(action: action) {
					Image(systemName: "checkmark")
				}
				.buttonStyle(.glassProminent)
				.tint(.accentColor)
				.accessibilityLabel(Text(.localized("Done")))
			} else {
				Button(action: action) {
					Image(systemName: "checkmark.circle.fill")
				}
				.accessibilityLabel(Text(.localized("Done")))
			}
		} else {
			Button(.localized("Edit"), action: action)
		}
	}
}
