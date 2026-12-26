import SwiftUI
import NimbleViews

/// Editing an app's identifier: the field, with the identifiers it can be set to in one tap.
struct SigningIdentifierView: View {
	@Environment(\.dismiss) private var dismiss
	@State private var _text: String

	let original: String
	/// What the selected certificate's profile calls for, when it names one.
	let certificate: String?
	let acceptsAny: Bool
	let onSave: (String) -> Void

	init(current: String, original: String, certificate: String?, acceptsAny: Bool, onSave: @escaping (String) -> Void) {
		__text = State(initialValue: current)
		self.original = original
		self.certificate = certificate
		self.acceptsAny = acceptsAny
		self.onSave = onSave
	}

	var body: some View {
		NavigationStack {
			Form {
				Section {
					HStack {
						TextField(original, text: $_text)
							.textInputAutocapitalization(.never)
							.autocorrectionDisabled()
							.keyboardType(.URL)
						if !_text.isEmpty {
							Button {
								_text = ""
							} label: {
								Image(systemName: "xmark.circle.fill")
									.foregroundStyle(Color(uiColor: .tertiaryLabel))
							}
							.buttonStyle(.plain)
							.accessibilityLabel(Text(.localized("Clear")))
						}
					}
				} footer: {
					Text(.localized("Changing the identifier installs this as a separate app."))
				}

				Section {
					if let certificate {
						_choice(.localized("From Certificate"), certificate)
					}
					if !original.isEmpty {
						_choice(.localized("Original"), original)
					}
				} footer: {
					if acceptsAny {
						Text(.localized("Your certificate works with any identifier."))
					}
				}
			}
			.navigationTitle(.localized("Identifier"))
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button(.localized("Cancel")) { dismiss() }
				}
				ToolbarItem(placement: .confirmationAction) {
					Button(.localized("Save")) {
						onSave(_text)
						dismiss()
					}
				}
			}
		}
		.presentationDetents([.medium, .large])
	}

	private func _choice(_ title: String, _ value: String) -> some View {
		Button {
			_text = value
		} label: {
			HStack {
				VStack(alignment: .leading, spacing: 2) {
					Text(title)
						.foregroundStyle(.primary)
					Text(value)
						.font(.caption)
						.foregroundStyle(.secondary)
						.lineLimit(1)
						.truncationMode(.middle)
				}
				Spacer()
				if _text == value {
					Image(systemName: "checkmark")
						.font(.body.weight(.semibold))
				}
			}
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
	}
}
