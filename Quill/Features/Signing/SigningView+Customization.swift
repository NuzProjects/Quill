import NimbleViews
import SwiftUI

/// The icon, name, identifier and version.
extension SigningView {
	@ViewBuilder
	func _customizationOptions(for app: AppInfoPresentable) -> some View {
		NBSection(.localized("Customization")) {
			Menu {
				Button(.localized("Select Alternative Icon"), systemImage: "app.dashed") { _isAltPickerPresenting = true }
				Button(.localized("Choose from Files"), systemImage: "folder") { _isFilePickerPresenting = true }
				Button(.localized("Choose from Photos"), systemImage: "photo") { _isImagePickerPresenting = true }
				Button(.localized("Paste Image"), systemImage: "doc.on.clipboard") { _pasteIcon() }
				Button(.localized("From a Link"), systemImage: "link") {
					_iconLink = ""
					_isIconLinkPresenting = true
				}
				if appIcon != nil {
					Button(.localized("Use Original Icon"), systemImage: "arrow.uturn.backward", role: .destructive) { appIcon = nil }
				}
			} label: {
				ZStack {
					if let icon = appIcon {
						Image(uiImage: icon)
							.appIconStyle()
					} else {
						FRAppIconView(app: app, size: 56)
					}
					if _isDownloadingIcon { ProgressView() }
				}
				.accessibilityElement(children: .ignore)
				.accessibilityLabel(String.localized("Change App Icon"))
			}
			.alert(.localized("Icon from a Link"), isPresented: $_isIconLinkPresenting) {
				TextField("https://", text: $_iconLink)
					.keyboardType(.URL)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
				Button(.localized("Cancel"), role: .cancel) {}
				Button(.localized("Download")) { _downloadIcon() }
			} message: {
				Text(.localized("Paste a link to a PNG or JPEG image."))
			}

			_editCell(.name)
			_editCell(.identifier)
			_editCell(.version)
			Picker(selection: $_temporaryOptions.appCategory) {
				Text(.localized("Automatic")).tag(Options.AppCategory?.none)
				ForEach(Options.AppCategory.allCases) { category in
					Text(category.localizedDescription).tag(Options.AppCategory?.some(category))
				}
			} label: {
				Text(.localized("App Library Folder"))
			}
			if app.identifier != nil {
				Toggle(isOn: $_rememberLook) {
					VStack(alignment: .leading, spacing: 2) {
						Text(.localized("Remember Icon and Name"))
						Text(.localized("Use them again next time you sign this app."))
							.font(.caption)
							.foregroundStyle(.secondary)
					}
				}
			}
		}
	}

	private func _pasteIcon() {
		guard let image = UIPasteboard.general.image?.resizeToSquare() else {
			UIAlertController.showAlertWithOk(
				title: .localized("No Image Copied"),
				message: .localized("Copy an image first, then try again.")
			)
			return
		}
		appIcon = image
	}

	private func _downloadIcon() {
		let link = _iconLink
		_isDownloadingIcon = true
		Task { @MainActor in
			defer { _isDownloadingIcon = false }
			do {
				appIcon = try await CustomAppLook.downloadIcon(from: link)
			} catch {
				UIAlertController.showAlertWithOk(
					title: .localized("Couldn't Get That Image"),
					message: .localized("Make sure the link goes straight to a PNG or JPEG image.")
				)
			}
		}
	}

	/// Saves or clears the remembered icon and name, depending on the toggle.
	func _storeLook() {
		guard let identifier = app.identifier else { return }
		if _rememberLook {
			let name = _temporaryOptions.appName.flatMap { $0 == app.name ? nil : $0 }
			CustomAppLook.save(icon: appIcon, name: name, for: identifier)
		} else if CustomAppLook.hasSaved(for: identifier) {
			CustomAppLook.forget(identifier)
		}
	}

	@ViewBuilder
	private func _editCell(_ field: EditableField) -> some View {
		Button {
			_editingField = field
		} label: {
			LabeledContent(field.title) {
				Text(_value(of: field) ?? .localized("Unknown"))
					.lineLimit(1)
					.truncationMode(.middle)
			}
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
	}

	func _editor(for field: EditableField) -> SigningFieldView {
		var choices: [SigningFieldView.Choice] = []
		if field == .identifier, let match = _certificateIdentifier {
			choices.append(.init(title: .localized("From Certificate"), value: match))
		}
		choices.append(.init(title: .localized("Original"), value: _original(of: field)))
		return SigningFieldView(
			title: field.title,
			current: _value(of: field) ?? "",
			placeholder: _original(of: field),
			choices: choices,
			fieldFooter: field == .identifier ? .localized("Changing the identifier installs this as a separate app.") : nil,
			choicesFooter: field == .identifier && _certificateAcceptsAny ? .localized("Your certificate works with any identifier.") : nil,
			keyboard: field == .identifier ? .URL : field == .version ? .numbersAndPunctuation : .default,
			capitalization: field == .name ? .words : .never,
			onSave: { _saveEdit(field, $0) }
		)
	}

	private func _value(of field: EditableField) -> String? {
		switch field {
		case .name: _temporaryOptions.appName ?? app.name
		case .identifier: _temporaryOptions.appIdentifier ?? app.identifier
		case .version: _temporaryOptions.appVersion ?? app.version
		}
	}

	private func _original(of field: EditableField) -> String {
		switch field {
		case .name: app.name ?? ""
		case .identifier: app.identifier ?? ""
		case .version: app.version ?? ""
		}
	}

	/// The selected certificate's `application-identifier`. Apple ID certificates register their own while signing.
	private var _certificateApplicationID: String? {
		guard _temporaryOptions.signingOption == .default, let cert = _selectedCert(), !AppleIDAccount.isAppleID(cert) else { return nil }
		return Storage.shared.getProvisionFileDecoded(for: cert)?.Entitlements?["application-identifier"]?.value as? String
	}

	private var _certificateIdentifier: String? {
		guard let applicationID = _certificateApplicationID, let original = app.identifier else { return nil }
		return CertificateRules.bundleIdentifier(matching: applicationID, original: original)
	}

	/// A bare `TEAMID.*` profile, which has no identifier of its own to offer.
	private var _certificateAcceptsAny: Bool {
		let parts = _certificateApplicationID?.split(separator: ".")
		return parts?.count == 2 && parts?.last == "*"
	}

	private func _saveEdit(_ field: EditableField, _ value: String) {
		let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
		// Empty, or unchanged from the app's own value, means "leave it as it is".
		let stored: String? = (trimmed.isEmpty || trimmed == _original(of: field)) ? nil : trimmed
		switch field {
		case .name: _temporaryOptions.appName = stored
		case .identifier: _temporaryOptions.appIdentifier = stored
		case .version: _temporaryOptions.appVersion = stored
		}
	}
}
