import SwiftUI
import NimbleViews

/// The app extensions (share sheets, widgets, keyboards, Safari extensions…) an app carries,
/// and whether signing with the current certificate will keep them.
struct SigningExtensionsView: View {
	struct Item: Identifiable {
		let id: String
		let name: String
		let identifier: String?
		let kind: String?
		let folder: String
	}

	@State private var _items: [Item]?
	@State private var _registeredIDs: [DeveloperBundleID]?
	@State private var _isLoadingBudget = false
	@State private var _budgetError: String?

	var app: AppInfoPresentable
	@Binding var removed: [String]
	@Binding var kept: [String]
	var certificate: CertificatePair?
	/// The certificate is a free Apple ID one, so extensions are removed unless explicitly kept.
	var autoRemoved: Bool
	/// The certificate's profile is for one app ID, so extensions may not install.
	var profileIsExplicit: Bool

	var body: some View {
		NBList(.localized("App Extensions")) {
			if autoRemoved, let cert = certificate, let marker = AppleIDAccount.marker(for: cert) {
				let used = AppIDUsage.recent(teamID: marker.teamID).count
				let remaining = max(0, AppIDUsage.weeklyLimit - used)
				NBSection(.localized("Apple ID App IDs")) {
					LabeledContent(.localized("Used this week"), value: "\(used) / \(AppIDUsage.weeklyLimit)")
					LabeledContent(.localized("Estimated spare"), value: "\(remaining)")
					if let nextSlot = AppIDUsage.nextSlot(teamID: marker.teamID), used >= AppIDUsage.weeklyLimit {
						LabeledContent(.localized("Next slot resets"), value: nextSlot.formatted(.relative(presentation: .named)))
					}
					Button {
						Task { await _loadRegistered(cert) }
					} label: {
						HStack {
							Label(.localized("Load Registered App IDs"), systemImage: "list.bullet")
							Spacer()
							if _isLoadingBudget { ProgressView() }
						}
					}
					.disabled(_isLoadingBudget)
					if let _budgetError {
						Text(_budgetError).font(.caption).foregroundStyle(.red)
					}
					if let ids = _registeredIDs {
						ForEach(ids) { item in
							Text(item.identifier).font(.caption.monospaced()).textSelection(.enabled)
						}
					}
				} footer: {
					Text(.localized("Each extension you keep on a free Apple ID uses one extra App ID slot from Apple's 10/week limit. Re-signing an already registered ID is free."))
				}
			}

			if let items = _items {
				if items.isEmpty {
					Text(.localized("This app has no extensions."))
						.font(.footnote)
						.foregroundStyle(.secondary)
				} else {
					Section {
						ForEach(items) { item in
							Toggle(isOn: keepBinding(item)) {
								VStack(alignment: .leading, spacing: 3) {
									Text(item.name)
									if let identifier = item.identifier {
										Text(identifier).font(.caption).foregroundStyle(.secondary)
									}
									if let kind = item.kind {
										Text(kind).font(.caption).foregroundStyle(.secondary)
									}
								}
							}
						}
					} header: {
						Text(.localized("Keep when signing"))
					} footer: {
						Text(footer)
					}
				}
			} else {
				ProgressView()
			}
		}
		.task { await _load() }
	}

	private func keepBinding(_ item: Item) -> Binding<Bool> {
		Binding(
			get: {
				if autoRemoved {
					return kept.contains(item.folder)
				}
				return !removed.contains(item.folder)
			},
			set: { keep in
				if autoRemoved {
					kept.removeAll { $0 == item.folder }
					removed.removeAll { $0 == item.folder }
					if keep { kept.append(item.folder) }
				} else {
					removed.removeAll { $0 == item.folder }
					if !keep { removed.append(item.folder) }
				}
			}
		)
	}

	private var footer: String {
		if autoRemoved {
			return .localized("Free Apple ID accounts remove extensions by default to save App IDs. Turn on a specific extension (such as a widget) if you have spare App IDs available — Quill will provision and embed its own profile.")
		}
		if profileIsExplicit {
			return .localized("Quill keeps the extensions you leave on. This certificate's profile is for one app ID, so iOS may refuse to install the app with them. If it does, turn them off or use a wildcard (*) certificate.")
		}
		return .localized("Quill keeps the extensions you leave on. Turn one off to remove it from the signed app.")
	}

	private func _loadRegistered(_ cert: CertificatePair) async {
		_isLoadingBudget = true
		_budgetError = nil
		defer { _isLoadingBudget = false }
		do {
			_registeredIDs = try await AppleIDAccount.listRegisteredBundleIDs(cert)
		} catch {
			_budgetError = error.localizedDescription
		}
	}

	private func _load() async {
		guard let directory = Storage.shared.getAppDirectory(for: app) else { _items = []; return }
		_items = await Task.detached(priority: .userInitiated) {
			AppCompatibility.appExtensions(in: directory).map { path in
				let url = directory.appendingPathComponent(path)
				let info = (NSDictionary(contentsOf: url.appendingPathComponent("Info.plist")) as? [String: Any]) ?? [:]
				let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? url.deletingPathExtension().lastPathComponent
				let point = ((info["NSExtension"] as? [String: Any])?["NSExtensionPointIdentifier"] as? String)
					?? ((info["EXAppExtensionAttributes"] as? [String: Any])?["EXExtensionPointIdentifier"] as? String)
				return Item(id: path, name: name, identifier: info["CFBundleIdentifier"] as? String, kind: point.map(Self.kind(of:)), folder: path)
			}
		}.value
	}

	private static func kind(of point: String) -> String {
		switch point {
		case "com.apple.widgetkit-extension": .localized("Widget")
		case "com.apple.share-services": .localized("Share sheet")
		case "com.apple.Safari.web-extension", "com.apple.Safari.extension": .localized("Safari extension")
		case "com.apple.keyboard-service": .localized("Keyboard")
		case "com.apple.usernotifications.service", "com.apple.usernotifications.content-extension": .localized("Notifications")
		case "com.apple.intents-service", "com.apple.intents-ui-service": .localized("Siri and Shortcuts")
		case "com.apple.fileprovider-nonui", "com.apple.fileprovider-actionsui": .localized("Files")
		default: point
		}
	}
}
