import Foundation

/// Which loose images in an app are its icons.
enum IconRules {
	/// The name to list in Info.plist for a file, or nil when it isn't named like an app icon.
	/// "AppIcon60x60@2x~ipad.png" gives "AppIcon60x60".
	static func iconName(file: String) -> String? {
		guard file.lowercased().hasSuffix(".png") else { return nil }
		var base = String(file.dropLast(4))
		if let mark = base.firstIndex(where: { $0 == "@" || $0 == "~" }) { base = String(base[..<mark]) }
		let name = base.lowercased()
		// Only these starts: taking every name with "icon" in it picks up artwork like "tab_icon".
		return name.hasPrefix("appicon") || name.hasPrefix("icon") ? base : nil
	}
}
