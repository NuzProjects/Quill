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

	var app: AppInfoPresentable
	var willBeRemoved: Bool

	var body: some View {
		NBList(.localized("App Extensions")) {
			if let items = _items {
				if items.isEmpty {
					Text(.localized("This app has no extensions."))
						.font(.footnote)
						.foregroundStyle(.secondary)
				} else {
					Section {
						ForEach(items) { item in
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
					} footer: {
						Text(willBeRemoved
							? String.localized("The selected certificate's profile only covers one app ID, so Quill removes these when signing. A wildcard (*) certificate keeps them.")
							: String.localized("The selected certificate keeps these when signing."))
					}
				}
			} else {
				ProgressView()
			}
		}
		.task { await _load() }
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
