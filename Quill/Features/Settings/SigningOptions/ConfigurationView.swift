import SwiftUI
import NimbleViews

/// Rules for replacing display names while signing. Opened from Settings → Signing.
struct DisplayNameRulesView: View {
	@StateObject private var _optionsManager = OptionsManager.shared

	var body: some View {
		ConfigurationDictView(
			title: .localized("Display Names"),
			dataDict: $_optionsManager.options.displayNames
		)
		.onChange(of: _optionsManager.options) { _ in
			_optionsManager.saveOptions()
		}
	}
}

/// Rules for replacing bundle identifiers while signing. Opened from Settings → Signing.
struct IdentifierRulesView: View {
	@StateObject private var _optionsManager = OptionsManager.shared

	var body: some View {
		ConfigurationDictView(
			title: .localized("Identifiers"),
			dataDict: $_optionsManager.options.identifiers
		)
		.onChange(of: _optionsManager.options) { _ in
			_optionsManager.saveOptions()
		}
	}
}

/// Default signing options page, opened from Settings → Signing.
struct DefaultSigningOptionsView: View {
	@StateObject private var _optionsManager = OptionsManager.shared

	var body: some View {
		NBList(.localized("Default Signing Options")) {
			SigningOptionsView(options: $_optionsManager.options)
		}
		.onChange(of: _optionsManager.options) { _ in
			_optionsManager.saveOptions()
		}
	}
}

/// Installation method page, opened from Settings → Installation; holds the method and its server or idevice options.
struct InstallationSettingsView: View {
	var body: some View {
		NBList(.localized("Installation Method")) {
			InstallationView()
		}
	}
}
