import NimbleViews
import SwiftUI

/// The Advanced section.
extension SigningView {
	@ViewBuilder
	func _customizationProperties(for app: AppInfoPresentable) -> some View {
		NBSection(.localized("Advanced")) {
			_extensionsCell()

			NavigationLink {
				SigningTweaksView(
					options: $_temporaryOptions,
					app: app,
					findings: $_tweakFindings
				)
			} label: {
				LabeledContent(.localized("Tweaks")) {
					Text(_temporaryOptions.injectionFiles.isEmpty ? String.localized("None") : "\(_temporaryOptions.injectionFiles.count)")
				}
			}

			// A hand-made disclosure row: the system one always draws its arrow in the accent color.
			Button {
				withAnimation(.snappy) { _modifyExpanded.toggle() }
			} label: {
				HStack {
					Text(.localized("Modify"))
						.foregroundStyle(.primary)
					Spacer()
					Image(systemName: "chevron.right")
						.font(.footnote.weight(.semibold))
						.foregroundStyle(Color(uiColor: .tertiaryLabel))
						.rotationEffect(.degrees(_modifyExpanded ? 90 : 0))
				}
				.contentShape(Rectangle())
			}
			.buttonStyle(.plain)

			if _modifyExpanded {
				Group {
					NavigationLink(.localized("Existing Dylibs")) {
						SigningDylibView(
							app: app,
							options: $_temporaryOptions.optional()
						)
					}

					NavigationLink(.localized("Frameworks & PlugIns")) {
						SigningFrameworksView(
							app: app,
							options: $_temporaryOptions.optional()
						)
					}

					NavigationLink(.localized("Entitlements") + " (BETA)") {
						SigningEntitlementsView(
							bindingValue: $_temporaryOptions.appEntitlementsFile
						)
					}

					NavigationLink(.localized("Custom Plist & Entitlements")) {
						SigningCustomPlistView(
							infoEntries: $_temporaryOptions.customInfoPlistEntries,
							entitlementEntries: $_temporaryOptions.customEntitlementsOverrides,
							hasCustomEntitlementsFile: _temporaryOptions.appEntitlementsFile != nil
						)
					}

					NavigationLink(.localized("Mach-O Inspector")) {
						SigningInspectorView(app: app)
					}
				}
				.padding(.leading, 16)
			}

			if let id = app.identifier {
				Menu {
					Button(.localized("Save Preset for This App"), systemImage: "square.and.arrow.down") {
						SigningPresets.shared.save(_temporaryOptions, for: id)
					}
					if let saved = SigningPresets.shared.preset(for: id) {
						Button(.localized("Load Saved Preset"), systemImage: "arrow.counterclockwise") {
							_temporaryOptions = saved
						}
						Button(.localized("Delete Saved Preset"), systemImage: "trash", role: .destructive) {
							SigningPresets.shared.remove(for: id)
						}
					}
				} label: {
					LabeledContent(.localized("Preset")) {
						Text(SigningPresets.shared.preset(for: id) != nil ? String.localized("Saved") : String.localized("Default"))
					}
				}
			}

			NavigationLink(.localized("Properties")) {
				Form { SigningOptionsView(
					options: $_temporaryOptions,
					temporaryOptions: _optionsManager.options
				)}
				.navigationTitle(.localized("Properties"))
			}
		}
	}

	@ViewBuilder
	private func _extensionsCell() -> some View {
		NavigationLink {
			SigningExtensionsView(
				app: app,
				removed: $_temporaryOptions.removedExtensions,
				kept: $_temporaryOptions.keptExtensions,
				certificate: _selectedCert(),
				autoRemoved: _extensionsWillBeRemoved,
				profileIsExplicit: _profileIsExplicit
			)
		} label: {
			LabeledContent(.localized("App Extensions")) {
				Text(_extensionSummary)
			}
		}
	}

	private var _extensionSummary: String {
		guard let count = _extensionCount else { return "" }
		if count == 0 { return .localized("None") }
		let removed = _extensionsWillBeRemoved
			? max(0, count - _temporaryOptions.keptExtensions.count)
			: min(_temporaryOptions.removedExtensions.count, count)
		return removed == 0 ? "\(count)" : String(format: .localized("%ld, %ld removed"), count, removed)
	}

	private var _extensionsWillBeRemoved: Bool {
		guard _temporaryOptions.signingOption == .default, let cert = _selectedCert() else { return false }
		return AppCompatibility.extensionsAreRemoved(for: cert)
	}

	private var _profileIsExplicit: Bool {
		guard let cert = _selectedCert() else { return false }
		return AppCompatibility.profileIsExplicit(for: cert)
	}
}
