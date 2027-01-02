import UIKit

/// Changes to the app's Info.plist, its extensions' ones and its icon.
extension SigningHandler {
	func _applyOptions(_ options: Options, to infoDictionary: NSMutableDictionary, of app: URL) throws {
		if options.fileSharing {
			// The Files app lists an app's folder only when it can also open those files in place.
			infoDictionary["UISupportsDocumentBrowser"] = true
			infoDictionary["UIFileSharingEnabled"] = true
			infoDictionary["LSSupportsOpeningDocumentsInPlace"] = true
		}
		if options.itunesFileSharing { infoDictionary["UIFileSharingEnabled"] = true }
		if options.proMotion { infoDictionary["CADisableMinimumFrameDurationOnPhone"] = true }
		if options.gameMode { infoDictionary["GCSupportsGameMode"] = true }
		if options.ipadFullscreen { infoDictionary["UIRequiresFullScreen"] = true }
		if options.removeURLScheme { infoDictionary.removeObject(forKey: "CFBundleURLTypes") }

		if options.appAppearance != .default {
			infoDictionary["UIUserInterfaceStyle"] = options.appAppearance.rawValue
		}
		if options.minimumAppRequirement != .default {
			infoDictionary["MinimumOSVersion"] = options.minimumAppRequirement.rawValue
		}

		if let category = options.appCategory {
			infoDictionary["LSApplicationCategoryType"] = category.rawValue
		}

		if options.experiment_disableLiquidGlass { infoDictionary["UIDesignRequiresCompatibility"] = true }
		if options.experiment_supportLiquidGlass { infoDictionary["UIDesignRequiresCompatibility"] = false }

		infoDictionary.removeObject(forKey: "UISupportedDevices")

		if let customIdentifier = options.appIdentifier {
			ReplacementIdentity(bundleIdentifier: customIdentifier).apply(to: infoDictionary)
		}
		if let customName = options.appName {
			infoDictionary["CFBundleDisplayName"] = customName
			infoDictionary["CFBundleName"] = customName
		}
		if let customVersion = options.appVersion {
			infoDictionary["CFBundleShortVersionString"] = customVersion
			infoDictionary["CFBundleVersion"] = customVersion
		}

		for (key, rawValue) in options.customInfoPlistEntries {
			let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
			guard !trimmedKey.isEmpty else { continue }
			infoDictionary[trimmedKey] = DeveloperToolsRules.parsePlistValue(rawValue)
		}

		try infoDictionary.write(to: app.appendingPathComponent("Info.plist"))
	}

	/// Points the home screen at the icon images inside the app, for apps whose icon comes out blank.
	func _useLooseIcons(in infoDictionary: NSMutableDictionary, app: URL) throws {
		let files = (try? _fileManager.contentsOfDirectory(atPath: app.path)) ?? []
		let names = Set(files.compactMap { file -> String? in
			guard
				let name = IconRules.iconName(file: file),
				let image = UIImage(contentsOfFile: app.appendingPathComponent(file).path),
				image.size.width == image.size.height,
				image.size.width * image.scale >= 60
			else { return nil }
			return name
		})
		guard !names.isEmpty else { return }
		for key in ["CFBundleIcons", "CFBundleIcons~ipad"] {
			var icons = (infoDictionary[key] as? [String: Any]) ?? [:]
			var primary = (icons["CFBundlePrimaryIcon"] as? [String: Any]) ?? [:]
			primary["CFBundleIconFiles"] = names.sorted()
			// With a catalog name, iOS looks there first, which is what came out blank.
			primary["CFBundleIconName"] = nil
			icons["CFBundlePrimaryIcon"] = primary
			infoDictionary[key] = icons
		}
		infoDictionary.removeObject(forKey: "CFBundleIconName")
		try infoDictionary.write(to: app.appendingPathComponent("Info.plist"))
	}

	func _replaceIcon(in infoDictionary: NSMutableDictionary, with image: UIImage, to app: URL) throws {
		let imageSizes = [
			(width: 120, height: 120, name: "FRIcon60x60@2x.png"),
			(width: 152, height: 152, name: "FRIcon76x76@2x~ipad.png")
		]

		for imageSize in imageSizes {
			let resizedImage = image.resize(imageSize.width, imageSize.height)
			let imageData = resizedImage.pngData()
			let fileURL = app.appendingPathComponent(imageSize.name)

			try imageData?.write(to: fileURL)
		}

		let cfBundleIcons: [String: Any] = [
			"CFBundlePrimaryIcon": [
				"CFBundleIconFiles": ["FRIcon60x60"],
				"CFBundleIconName": "FRIcon"
			]
		]

		let cfBundleIconsIpad: [String: Any] = [
			"CFBundlePrimaryIcon": [
				"CFBundleIconFiles": ["FRIcon60x60", "FRIcon76x76"],
				"CFBundleIconName": "FRIcon"
			]
		]

		infoDictionary["CFBundleIcons"] = cfBundleIcons
		infoDictionary["CFBundleIcons~ipad"] = cfBundleIconsIpad

		try infoDictionary.write(to: app.appendingPathComponent("Info.plist"))
	}

	func _modifyLocalesForName(_ name: String, for app: URL) throws {
		let localizationBundles = try _fileManager
			.contentsOfDirectory(at: app, includingPropertiesForKeys: nil)
			.filter { $0.pathExtension == "lproj" }

		localizationBundles.forEach { bundleURL in
			let plistURL = bundleURL.appendingPathComponent("InfoPlist.strings")

			guard
				_fileManager.fileExists(atPath: plistURL.path),
				let dictionary = NSMutableDictionary(contentsOf: plistURL)
			else {
				return
			}

			dictionary["CFBundleDisplayName"] = name
			dictionary.write(toFile: plistURL.path, atomically: true)
		}
	}

	func _modifyPluginIdentifiers(
		old oldIdentifier: String,
		new newIdentifier: String,
		for app: URL
	) throws {
		let pluginBundles = _enumerateFiles(at: app) {
			DeveloperToolsRules.isRewritablePluginBundle($0)
		}

		for bundleURL in pluginBundles {
			let infoPlistURL = bundleURL.appendingPathComponent("Info.plist")

			guard let infoDict = NSDictionary(contentsOf: infoPlistURL)?.mutableCopy() as? NSMutableDictionary else {
				continue
			}

			var didChange = false
			/// Swaps the app's identifier in one value, if it's there.
			@discardableResult
			func replaceIdentifier(_ key: String, in dictionary: NSMutableDictionary) -> Bool {
				guard let oldValue = dictionary[key] as? String else { return false }
				let newValue = oldValue.replacingOccurrences(of: oldIdentifier, with: newIdentifier)
				guard oldValue != newValue else { return false }
				dictionary[key] = newValue
				didChange = true
				return true
			}

			replaceIdentifier("CFBundleIdentifier", in: infoDict)
			replaceIdentifier("WKCompanionAppBundleIdentifier", in: infoDict)
			if let extensionDict = (infoDict["NSExtension"] as? NSDictionary)?.mutableCopy() as? NSMutableDictionary {
				if
					let attributes = (extensionDict["NSExtensionAttributes"] as? NSDictionary)?.mutableCopy() as? NSMutableDictionary,
					replaceIdentifier("WKAppBundleIdentifier", in: attributes)
				{
					extensionDict["NSExtensionAttributes"] = attributes
				}
				replaceIdentifier("NSExtensionFileProviderDocumentGroup", in: extensionDict)
				infoDict["NSExtension"] = extensionDict
			}

			if didChange {
				infoDict.write(to: infoPlistURL, atomically: true)
			}
		}
	}
}
