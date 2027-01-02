import SwiftUI
import NimbleViews

/// Editing one of an app's values: the field, with what it can be set to in one tap.
struct SigningFieldView: View {
	struct Choice: Identifiable {
		let title: String
		let value: String
		var id: String { title }
	}

	@Environment(\.dismiss) private var dismiss
	@State private var _text: String

	let title: String
	/// Shown in the empty field.
	let placeholder: String
	let choices: [Choice]
	var fieldFooter: String? = nil
	var choicesFooter: String? = nil
	var keyboard: UIKeyboardType = .default
	var capitalization: TextInputAutocapitalization = .never
	let onSave: (String) -> Void

	init(
		title: String,
		current: String,
		placeholder: String,
		choices: [Choice],
		fieldFooter: String? = nil,
		choicesFooter: String? = nil,
		keyboard: UIKeyboardType = .default,
		capitalization: TextInputAutocapitalization = .never,
		onSave: @escaping (String) -> Void
	) {
		__text = State(initialValue: current)
		self.title = title
		self.placeholder = placeholder
		self.choices = choices.filter { !$0.value.isEmpty }
		self.fieldFooter = fieldFooter
		self.choicesFooter = choicesFooter
		self.keyboard = keyboard
		self.capitalization = capitalization
		self.onSave = onSave
	}

	var body: some View {
		NavigationStack {
			Form {
				Section {
					HStack {
						TextField(placeholder, text: $_text)
							.textInputAutocapitalization(capitalization)
							.autocorrectionDisabled()
							.keyboardType(keyboard)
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
					if let fieldFooter {
						Text(fieldFooter)
					}
				}

				Section {
					ForEach(choices) { choice in
						_choice(choice.title, choice.value)
					}
				} footer: {
					if let choicesFooter {
						Text(choicesFooter)
					}
				}
			}
			.navigationTitle(title)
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
						.accessibilityLabel(String.localized("Selected"))
				}
			}
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
	}
}
