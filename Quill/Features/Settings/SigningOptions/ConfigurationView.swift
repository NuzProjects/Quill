import SwiftUI
import NimbleViews
import Zip

struct ConfigurationView: View {
	@StateObject private var _optionsManager = OptionsManager.shared
	@State var isRandomAlertPresenting = false
	@State var randomString = ""
	@AppStorage("Feather.compressionLevel") private var _compressionLevel: Int = ZipCompression.DefaultCompression.rawValue
	@AppStorage("Feather.useShareSheetForArchiving") private var _useShareSheet: Bool = false
	@AppStorage("Quill.signAfterOpening") private var _signAfterOpening: Bool = true

	var body: some View {
		NBList(.localized("Signing & Installation")) {
			NBSection(.localized("Replacement Rules")) {
				NavigationLink(destination: ConfigurationDictView(
					title: .localized("Display Names"),
					dataDict: $_optionsManager.options.displayNames
				)
				) {
					Label(.localized("Display Names"), systemImage: "character.cursor.ibeam")
				}
				NavigationLink(destination: ConfigurationDictView(
					title: .localized("Identifiers"),
					dataDict: $_optionsManager.options.identifiers
				)
				) {
					Label(.localized("Identifiers"), systemImage: "person.text.rectangle")
				}
			}footer: {
				Text(.localized("This allows you to set rules for automatically replacing the Bundle ID/Display Name when signing an app."))
			}
			NBSection(.localized("Defaults")) {
				NavigationLink(destination: DefaultSigningOptionsView()) {
					Label(.localized("Default Signing Options"), systemImage: "slider.horizontal.3")
				}
				NavigationLink(destination: InstallationSettingsView()) {
					Label(.localized("Installation Method"), systemImage: "arrow.down.app")
				}
			} footer: {
				Text(.localized("Choose the options applied to every app you sign, and how signed apps get installed."))
			}

			NBSection(.localized("Opening IPAs")) {
				Toggle(.localized("Sign Right After Opening"), systemImage: "signature", isOn: $_signAfterOpening)
			} footer: {
				Text(.localized("When you share an IPA to Quill from Safari, Files or another app, the signing screen opens as soon as it's imported."))
			}

			NBSection(.localized("Export")) {
				Picker(.localized("Compression Level"), systemImage: "archivebox", selection: $_compressionLevel) {
					ForEach(ZipCompression.allCases, id: \.rawValue) { level in
						Text(level.label).tag(level)
					}
				}
				Toggle(.localized("Show Sheet when Exporting"), systemImage: "square.and.arrow.up", isOn: $_useShareSheet)
			} footer: {
				Text(.localized("Toggling show sheet will present a share sheet after exporting to your files."))
			}
		}
		.toolbar {
			NBToolbarMenu(
				systemImage: "character.textbox",
				style: .icon,
				placement: .topBarTrailing
			) {
				_randomMenuItem()
			}
		}
		.alert(_optionsManager.options.ppqString, isPresented: $isRandomAlertPresenting) {
			_randomMenuAlert()
		}
		.onChange(of: _optionsManager.options) { _ in
			_optionsManager.saveOptions()
		}
	}
}

/// Sub-page of Signing & Installation holding the default signing options.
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

/// Sub-page of Signing & Installation holding the installation method and its server or idevice options.
struct InstallationSettingsView: View {
	var body: some View {
		NBList(.localized("Installation Method")) {
			InstallationView()
		}
	}
}

extension ConfigurationView {
	@ViewBuilder
	private func _randomMenuItem() -> some View {
		Section(_optionsManager.options.ppqString) {
			Button(.localized("Change")) {
				isRandomAlertPresenting = true
			}
			Button(.localized("Copy")) {
				UIPasteboard.general.string = _optionsManager.options.ppqString
				ClipboardImport.markOwnCopy()
			}
		}
	}

	@ViewBuilder
	private func _randomMenuAlert() -> some View {
		TextField(.localized("String"), text: $randomString)
		Button(.localized("Save")) {
			if !randomString.isEmpty {
				_optionsManager.options.ppqString = randomString
			}
		}

		Button(.localized("Cancel"), role: .cancel) {}
	}
}
