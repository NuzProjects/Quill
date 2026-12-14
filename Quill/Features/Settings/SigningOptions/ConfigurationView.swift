import SwiftUI
import NimbleViews

/// Rules for replacing display names while signing. Opened from Settings → Signing.
struct DisplayNameRulesView: View {
	@StateObject private var _optionsManager = OptionsManager.shared

	var body: some View {
		ConfigurationDictView(
			title: .localized("Display Names"),
			dataDict: $_optionsManager.options.displayNames,
			howTo: .localized("Rename apps automatically while signing. Tap + and enter an app's original name, then the name you want instead. Apps with a matching name are renamed every time you sign them."),
			emptyTitle: .localized("No Display Name Rules"),
			emptyMessage: .localized("For example, replace \"YouTube\" with \"YT\" and every signed copy shows the new name on your Home Screen.")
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
			dataDict: $_optionsManager.options.identifiers,
			howTo: .localized("Swap bundle identifiers automatically while signing. Tap + and enter an app's original Bundle ID, then the Bundle ID to use instead. This lets you install a second copy of an app next to the original."),
			emptyTitle: .localized("No Identifier Rules"),
			emptyMessage: .localized("For example, replace com.example.app with com.example.app2 to keep two copies installed.")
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
