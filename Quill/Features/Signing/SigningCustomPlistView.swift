import SwiftUI
import NimbleViews

/// Raw `Info.plist` and entitlement key/value overrides applied during signing.
struct SigningCustomPlistView: View {
	@Binding var infoEntries: [String: String]
	@Binding var entitlementEntries: [String: String]
	var hasCustomEntitlementsFile: Bool

	@State private var _newInfoKey = ""
	@State private var _newInfoValue = ""
	@State private var _newEntKey = ""
	@State private var _newEntValue = ""

	var body: some View {
		NBList(.localized("Custom Plist & Entitlements")) {
			NBSection(.localized("Info.plist Overrides")) {
				ForEach(infoEntries.keys.sorted(), id: \.self) { key in
					HStack {
						VStack(alignment: .leading) {
							Text(key).font(.caption.weight(.semibold))
							Text(infoEntries[key] ?? "").font(.caption.monospaced()).foregroundStyle(.secondary)
						}
						Spacer()
					}
					.swipeActions {
						Button(.localized("Delete"), role: .destructive) { infoEntries.removeValue(forKey: key) }
					}
				}
				TextField(.localized("Key (e.g. NSAllowsArbitraryLoads)"), text: $_newInfoKey)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.font(.system(.footnote, design: .monospaced))
				TextField(.localized("Value (true, 42, [\"a\"], or text)"), text: $_newInfoValue)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.font(.system(.footnote, design: .monospaced))
				Button(.localized("Add Info.plist Entry"), systemImage: "plus.circle") {
					let key = _newInfoKey.trimmingCharacters(in: .whitespacesAndNewlines)
					guard !key.isEmpty else { return }
					infoEntries[key] = _newInfoValue
					_newInfoKey = ""
					_newInfoValue = ""
				}
			} footer: {
				Text(.localized("Supports booleans (true/false), integers, decimals, JSON arrays/objects, and strings."))
			}

			NBSection(.localized("Entitlement Overrides")) {
				if hasCustomEntitlementsFile {
					Text(.localized("Disabled while a custom entitlements file is selected."))
						.font(.footnote)
						.foregroundStyle(.secondary)
				} else {
					ForEach(entitlementEntries.keys.sorted(), id: \.self) { key in
						VStack(alignment: .leading) {
							Text(key).font(.caption.weight(.semibold))
							Text(entitlementEntries[key] ?? "").font(.caption.monospaced()).foregroundStyle(.secondary)
						}
						.swipeActions {
							Button(.localized("Delete"), role: .destructive) { entitlementEntries.removeValue(forKey: key) }
						}
					}
					TextField(.localized("Key (e.g. get-task-allow)"), text: $_newEntKey)
						.textInputAutocapitalization(.never)
						.autocorrectionDisabled()
						.font(.system(.footnote, design: .monospaced))
					TextField(.localized("Value"), text: $_newEntValue)
						.textInputAutocapitalization(.never)
						.autocorrectionDisabled()
						.font(.system(.footnote, design: .monospaced))
					Button(.localized("Add Entitlement Override"), systemImage: "plus.circle") {
						let key = _newEntKey.trimmingCharacters(in: .whitespacesAndNewlines)
						guard !key.isEmpty else { return }
						entitlementEntries[key] = _newEntValue
						_newEntKey = ""
						_newEntValue = ""
					}
				}
			} footer: {
				Text(.localized("Overrides are merged on top of the active profile's entitlements before signing."))
			}
		}
	}
}
