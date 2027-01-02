import Foundation
import ZsignC
import UIKit
import OSLog

final class SigningHandler: NSObject {
	private let _fileManager = FileManager.default
	private let _uuid = UUID().uuidString
	var resultUUID: String { _uuid }
	private var _movedAppPath: URL?
	private let progressID: UUID?
	private var _app: AppInfoPresentable
	private var _options: Options
	private let _uniqueWorkDir: URL
	var appIcon: UIImage?
	var appCertificate: CertificatePair?
	private var _provisionOverride: URL?

	init(app: AppInfoPresentable, options: Options = OptionsManager.shared.options, progressID: UUID? = nil) {
		self.progressID = progressID
		self._app = app
		self._options = options
		self._uniqueWorkDir = _fileManager.temporaryDirectory
			.appendingPathComponent("QuillSigning_\(_uuid)", isDirectory: true)
		super.init()
	}

	func copy() async throws {
		guard let appUrl = await MainActor.run(body: { Storage.shared.getAppDirectory(for: _app) }) else {
			throw SigningFileHandlerError.appNotFound
		}

		try _fileManager.createDirectoryIfNeeded(at: _uniqueWorkDir)

		let movedAppURL = _uniqueWorkDir.appendingPathComponent(appUrl.lastPathComponent)

		try _fileManager.copyItem(at: appUrl, to: movedAppURL)
		_movedAppPath = movedAppURL
		Logger.misc.info("[\(self._uuid)] Moved Payload to: \(movedAppURL.path)")
	}

	func modify() async throws {
		guard let movedAppPath = _movedAppPath else {
			throw SigningFileHandlerError.appNotFound
		}

		guard
			let infoDictionary = NSDictionary(
				contentsOf: movedAppPath.appendingPathComponent("Info.plist")
			)?.mutableCopy() as? NSMutableDictionary
		else {
			throw SigningFileHandlerError.infoPlistNotFound
		}

		if
			_options.signingOption == .default,
			let certificate = appCertificate,
			AppleIDAccount.isAppleID(certificate),
			let originalIdentifier = infoDictionary["CFBundleIdentifier"] as? String
		{
			let provisioned = try await AppleIDAccount.provision(certificate, bundleIdentifier: _options.appIdentifier ?? originalIdentifier)
			let profileURL = _uniqueWorkDir.appendingPathComponent("AppleID.mobileprovision")
			try provisioned.profile.write(to: profileURL, options: .atomic)
			_provisionOverride = profileURL
			_options.appIdentifier = provisioned.bundleIdentifier
		}

		if
			let identifier = _options.appIdentifier,
			let oldIdentifier = infoDictionary["CFBundleIdentifier"] as? String
		{
			try await _modifyPluginIdentifiers(old: oldIdentifier, new: identifier, for: movedAppPath)
		}

		try await _modifyDict(using: infoDictionary, with: _options, to: movedAppPath)

		if let icon = appIcon {
			try await _modifyDict(using: infoDictionary, for: icon, to: movedAppPath)
		} else if _options.fixWhiteIcon == true {
			try _useLooseIcons(in: infoDictionary, app: movedAppPath)
		}

		if let name = _options.appName {
			try await _modifyLocalesForName(name, for: movedAppPath)
		}

		if !_options.removeFiles.isEmpty {
			try await _removeFiles(for: movedAppPath, from: _options.removeFiles)
		}

		try await _removePresetFiles(for: movedAppPath)
		try await _removeWatchIfNeeded(for: movedAppPath)

		if _options.removeWatchApp {
			try? _fileManager.removeItem(at: movedAppPath.appendingPathComponent("Watch"))
		}

		if _options.removeUnusedLanguages {
			_removeUnusedLanguages(in: movedAppPath)
		}

		if _options.experiment_supportLiquidGlass {
			try await _locateMachosAndChangeToSDK26(for: movedAppPath)
		}

		let tweaks = TweakFiles.resolve(_options.injectionFiles)
		if let name = tweaks.missing.first {
			throw SigningFileHandlerError.tweakMissing(name)
		}
		_options.injectionFiles = tweaks.found

		if _options.experiment_replaceSubstrateWithEllekit {
			try await _inject(for: movedAppPath, with: _options)
		} else {
			if !_options.injectionFiles.isEmpty {
				try await _inject(for: movedAppPath, with: _options)
			}
		}

		try await _locateMachosAndFixupArm64eSlice(for: movedAppPath)

		if _options.stripDebugSymbols {
			_removeDebugSymbols(in: movedAppPath)
		}

		try await _removeExtensionsIfNeeded(for: movedAppPath)

		if
			_options.signingOption == .default,
			let certificate = appCertificate,
			AppleIDAccount.isAppleID(certificate)
		{
			try await _provisionKeptExtensions(for: movedAppPath, certificate: certificate)
		}

		if _options.mergeEntitlements && _options.appEntitlementsFile == nil {
			try await _mergeEntitlements(for: movedAppPath, with: _options)
		}

		if !_options.customEntitlementsOverrides.isEmpty && _options.appEntitlementsFile == nil {
			try await _applyCustomEntitlementsOverrides(in: movedAppPath)
		}

		if _options.uniqueKeychainGroup == true, _options.signingOption == .default {
			try await _applyUniqueKeychainGroup(to: movedAppPath)
		}

		// Stop here if the person cancelled while Quill was preparing the app, before the slow signing step.
		if let progressID, await SigningProgress.shared.isCancelled(progressID) { throw CancellationError() }

		let handler = ZsignHandler(appUrl: movedAppPath, options: _options, cert: appCertificate, provisionOverride: _provisionOverride)
		try await handler.disinject()

		if
			_options.signingOption == .default,
			appCertificate != nil
		{
			await SigningProgress.shared.stage(progressID, .signing)
			try await handler.sign()
		} else if _options.signingOption == .onlyModify {
		} else {
			throw SigningFileHandlerError.missingCertifcate
		}

		if let error = handler.hadError { throw error }
		await SigningProgress.shared.stage(progressID, .saving)
		try await self.move()
		try await self.addToDatabase()
	}

	func move() async throws {
		guard let movedAppPath = _movedAppPath else {
			throw SigningFileHandlerError.appNotFound
		}

		var destinationURL = try await _directory()

		try _fileManager.createDirectoryIfNeeded(at: destinationURL)

		destinationURL = destinationURL.appendingPathComponent(movedAppPath.lastPathComponent)

		try _fileManager.moveItem(at: movedAppPath, to: destinationURL)
		Logger.misc.info("[\(self._uuid)] Moved App to: \(destinationURL.path)")

		try? _fileManager.removeItem(at: _uniqueWorkDir)
	}

	func addToDatabase() async throws {
		let directory = try await _directory()
		guard let appURL = _fileManager.getPath(in: directory, for: "app"), let bundle = Bundle(url: appURL) else { throw ReleaseError.invalidApp }
		try await MainActor.run {
			Storage.shared.addSigned(uuid: _uuid, source: _app.source, certificate: _options.signingOption != .default ? nil : appCertificate, appName: bundle.name, appIdentifier: bundle.bundleIdentifier, appVersion: bundle.version, appIcon: bundle.iconFileName) { _ in }
			Storage.shared.copySourceMetadata(from: _app.uuid, to: _uuid, kind: .signed)
			do { try Storage.shared.context.save() }
			catch { Storage.shared.context.rollback(); throw error }
			GitHubReleases.shared.copy(from: _app.uuid, to: _uuid)
			// Keep the tweaks, so an update can have them too.
			_options.injectionFiles = _options.injectionFiles.map { (try? TweakFiles.save($0))?.url ?? $0 }
			TweakFiles.remember(_options.injectionFiles, for: bundle.bundleIdentifier, inputWasSigned: _app.isSigned)
			SigningHistory.shared.record(_options, for: _uuid)
		}
	}

	private func _directory() async throws -> URL {
		_fileManager.signed(_uuid)
	}

	func clean() async throws {
		try _fileManager.removeFileIfNeeded(at: _uniqueWorkDir)
	}
}

extension SigningHandler {
	private func _modifyDict(using infoDictionary: NSMutableDictionary, with options: Options, to app: URL) async throws {
		if options.fileSharing {
			// The Files app lists an app's folder only when it can also open those files in place.
			infoDictionary.setObject(true, forKey: "UISupportsDocumentBrowser" as NSCopying)
			infoDictionary.setObject(true, forKey: "UIFileSharingEnabled" as NSCopying)
			infoDictionary.setObject(true, forKey: "LSSupportsOpeningDocumentsInPlace" as NSCopying)
		}
		if options.itunesFileSharing { infoDictionary.setObject(true, forKey: "UIFileSharingEnabled" as NSCopying) }
		if options.proMotion { infoDictionary.setObject(true, forKey: "CADisableMinimumFrameDurationOnPhone" as NSCopying) }
		if options.gameMode { infoDictionary.setObject(true, forKey: "GCSupportsGameMode" as NSCopying)}
		if options.ipadFullscreen { infoDictionary.setObject(true, forKey: "UIRequiresFullScreen" as NSCopying) }
		if options.removeURLScheme { infoDictionary.removeObject(forKey: "CFBundleURLTypes") }

		if options.appAppearance != .default {
			infoDictionary.setObject(options.appAppearance.rawValue, forKey: "UIUserInterfaceStyle" as NSCopying)
		}
		if options.minimumAppRequirement != .default {
			infoDictionary.setObject(options.minimumAppRequirement.rawValue, forKey: "MinimumOSVersion" as NSCopying)
		}

		if let category = options.appCategory {
			infoDictionary.setObject(category.rawValue, forKey: "LSApplicationCategoryType" as NSCopying)
		}

		if options.experiment_disableLiquidGlass { infoDictionary.setObject(true, forKey: "UIDesignRequiresCompatibility" as NSCopying) }
		if options.experiment_supportLiquidGlass { infoDictionary.setObject(false, forKey: "UIDesignRequiresCompatibility" as NSCopying) }

		if infoDictionary["UISupportedDevices"] != nil {
			infoDictionary.removeObject(forKey: "UISupportedDevices")
		}

		if let customIdentifier = options.appIdentifier {
			ReplacementIdentity(bundleIdentifier: customIdentifier).apply(to: infoDictionary)
		}
		if let customName = options.appName {
			infoDictionary.setObject(customName, forKey: "CFBundleDisplayName" as NSCopying)
			infoDictionary.setObject(customName, forKey: "CFBundleName" as NSCopying)
		}
		if let customVersion = options.appVersion {
			infoDictionary.setObject(customVersion, forKey: "CFBundleShortVersionString" as NSCopying)
			infoDictionary.setObject(customVersion, forKey: "CFBundleVersion" as NSCopying)
		}

		for (key, rawValue) in options.customInfoPlistEntries {
			let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
			guard !trimmedKey.isEmpty else { continue }
			infoDictionary.setObject(DeveloperToolsRules.parsePlistValue(rawValue), forKey: trimmedKey as NSCopying)
		}

		try infoDictionary.write(to: app.appendingPathComponent("Info.plist"))
	}

	/// Points the home screen at the icon images inside the app, for apps whose icon comes out blank.
	private func _useLooseIcons(in infoDictionary: NSMutableDictionary, app: URL) throws {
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

	private func _modifyDict(using infoDictionary: NSMutableDictionary, for image: UIImage, to app: URL) async throws {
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

	private func _modifyLocalesForName(_ name: String, for app: URL) async throws {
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

	private func _modifyPluginIdentifiers(
		old oldIdentifier: String,
		new newIdentifier: String,
		for app: URL
	) async throws {
		let pluginBundles = _enumerateFiles(at: app) {
			DeveloperToolsRules.isRewritablePluginBundle($0)
		}

		for bundleURL in pluginBundles {
			let infoPlistURL = bundleURL.appendingPathComponent("Info.plist")

			guard let infoDict = NSDictionary(contentsOf: infoPlistURL)?.mutableCopy() as? NSMutableDictionary else {
				continue
			}

			var didChange = false

			if let oldValue = infoDict["CFBundleIdentifier"] as? String {
				let newValue = oldValue.replacingOccurrences(of: oldIdentifier, with: newIdentifier)
				if oldValue != newValue {
					infoDict["CFBundleIdentifier"] = newValue
					didChange = true
				}
			}

			if let oldValue = infoDict["WKCompanionAppBundleIdentifier"] as? String {
				let newValue = oldValue.replacingOccurrences(of: oldIdentifier, with: newIdentifier)
				if oldValue != newValue {
					infoDict["WKCompanionAppBundleIdentifier"] = newValue
					didChange = true
				}
			}
			if let extensionDict = (infoDict["NSExtension"] as? NSDictionary)?.mutableCopy() as? NSMutableDictionary {
				if
					let attributes = (extensionDict["NSExtensionAttributes"] as? NSDictionary)?.mutableCopy() as? NSMutableDictionary,
					let oldValue = attributes["WKAppBundleIdentifier"] as? String
				{
					let newValue = oldValue.replacingOccurrences(of: oldIdentifier, with: newIdentifier)
					if oldValue != newValue {
						attributes["WKAppBundleIdentifier"] = newValue
						extensionDict["NSExtensionAttributes"] = attributes
						didChange = true
					}
				}

				if
					let oldValue = extensionDict["NSExtensionFileProviderDocumentGroup"] as? String
				{
					let newValue = oldValue.replacingOccurrences(of: oldIdentifier, with: newIdentifier)
					if oldValue != newValue {
						extensionDict["NSExtensionFileProviderDocumentGroup"] = newValue
						didChange = true
					}
				}

				infoDict["NSExtension"] = extensionDict
			}

			if didChange {
				infoDict.write(to: infoPlistURL, atomically: true)
			}
		}
	}

	private func _removePresetFiles(for app: URL) async throws {
		var files = [
			"_CodeSignature",
			"embedded.mobileprovision",
			"com.apple.WatchPlaceholder",
			"SignedByEsign"
		].map {
			app.appendingPathComponent($0)
		}

		await files += try _locateCodeSignatureDirectories(for: app)

		for file in files {
			try _fileManager.removeFileIfNeeded(at: file)
		}
	}

	/// Keeps app extensions unless the certificate is a free Apple ID one (unless explicitly kept) or the person turned some off.
	private func _removeExtensionsIfNeeded(for app: URL) async throws {
		var doomed = Set(_options.removedExtensions)
		let kept = Set(_options.keptExtensions)
		if let certificate = appCertificate, AppCompatibility.extensionsAreRemoved(for: certificate) {
			let autoDoomed = AppCompatibility.appExtensions(in: app).filter { !kept.contains($0) }
			doomed.formUnion(autoDoomed)
		}
		for path in AppCompatibility.appExtensions(in: app) where doomed.contains(path) {
			Logger.misc.info("[\(self._uuid)] Removing \(path)")
			try? _fileManager.removeItem(at: app.appendingPathComponent(path))
		}
	}

	/// Strips `.dSYM` and `.bcsymbolmap` debug bundles (including inside `PlugIns/`) so signing won't trip on them.
	private func _removeDebugSymbols(in app: URL) {
		guard let enumerator = _fileManager.enumerator(at: app, includingPropertiesForKeys: nil) else { return }
		var targets: [URL] = []
		for case let url as URL in enumerator {
			if DeveloperToolsRules.isDebugSymbolBundle(url.lastPathComponent) {
				targets.append(url)
				enumerator.skipDescendants()
			}
		}
		for url in targets {
			Logger.misc.info("[\(self._uuid)] Stripping debug artifact \(url.lastPathComponent)")
			try? _fileManager.removeItem(at: url)
		}
	}

	/// Provisions individual mobileprovision profiles for extensions the user chose to keep on a free Apple ID.
	private func _provisionKeptExtensions(for app: URL, certificate: CertificatePair) async throws {
		let kept = Set(_options.keptExtensions)
		let present = AppCompatibility.appExtensions(in: app).filter { kept.contains($0) }
		guard !present.isEmpty else { return }

		var pathByIdentifier: [String: URL] = [:]
		for path in present {
			let extURL = app.appendingPathComponent(path)
			let plistURL = extURL.appendingPathComponent("Info.plist")
			guard let dict = NSDictionary(contentsOf: plistURL) as? [String: Any],
			      let extID = dict["CFBundleIdentifier"] as? String,
			      !extID.isEmpty
			else { continue }
			pathByIdentifier[extID] = extURL
		}
		guard !pathByIdentifier.isEmpty else { return }

		let provisioned = try await AppleIDAccount.provisionExtensions(certificate, bundleIdentifiers: Array(pathByIdentifier.keys))
		for (extID, result) in provisioned {
			guard let extURL = pathByIdentifier[extID] else { continue }
			// If Apple's team suffix was appended during provisioning, keep the extension's Info.plist in sync.
			if result.bundleIdentifier != extID {
				let plistURL = extURL.appendingPathComponent("Info.plist")
				if let info = NSDictionary(contentsOf: plistURL)?.mutableCopy() as? NSMutableDictionary {
					info["CFBundleIdentifier"] = result.bundleIdentifier
					info.write(to: plistURL, atomically: true)
				}
			}
			try result.profile.write(to: extURL.appendingPathComponent("embedded.mobileprovision"), options: .atomic)
			Logger.misc.info("[\(self._uuid)] Provisioned kept extension \(result.bundleIdentifier)")
		}
	}

	/// Merges custom key/value entitlement overrides into `_options.appEntitlementsFile` (creating one if needed).
	private func _applyCustomEntitlementsOverrides(in app: URL) async throws {
		var dict: [String: Any] = [:]
		let override = _provisionOverride
		let provisionURL: URL? = await MainActor.run {
			override ?? self.appCertificate.flatMap { Storage.shared.getFile(.provision, from: $0) }
		}
		if let existing = _options.appEntitlementsFile,
		   let data = try? Data(contentsOf: existing),
		   let parsed = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any] {
			dict = parsed
		} else if let provisionURL,
		          let decoded = CertificateReader(provisionURL).decoded,
		          let ents = decoded.Entitlements {
			dict = ents.mapValues { $0.value }
		}
		for (key, rawValue) in _options.customEntitlementsOverrides {
			let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
			guard !trimmed.isEmpty else { continue }
			dict[trimmed] = DeveloperToolsRules.parsePlistValue(rawValue)
		}
		let data = try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
		let url = _uniqueWorkDir.appendingPathComponent(UUID().uuidString).appendingPathExtension("plist")
		try data.write(to: url, options: .atomic)
		_options.appEntitlementsFile = url
	}

	private func _applyUniqueKeychainGroup(to app: URL) async throws {
		let override = _provisionOverride
		let provisionURL: URL? = await MainActor.run {
			override ?? self.appCertificate.flatMap { Storage.shared.getFile(.provision, from: $0) }
		}
		// Read from disk: the identifier may have changed since signing started.
		guard
			let provisionURL,
			let decoded = CertificateReader(provisionURL).decoded,
			let team = decoded.TeamIdentifier.first,
			let profile = decoded.Entitlements?.mapValues({ $0.value }),
			let bundleID = NSDictionary(contentsOf: app.appendingPathComponent("Info.plist"))?["CFBundleIdentifier"] as? String
		else { return }

		var entitlements: [String: Any] = profile
		if
			let existing = _options.appEntitlementsFile,
			let data = try? Data(contentsOf: existing),
			let parsed = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any]
		{
			entitlements = parsed
		}
		let allowed = (profile[KeychainGroups.key] as? [Any] ?? []).compactMap { ($0 as? AnyCodable)?.value as? String ?? $0 as? String }
		guard let result = KeychainGroups.unique(in: entitlements, allowed: allowed, team: team, bundleID: bundleID) else {
			Logger.misc.warning("This profile doesn't allow a keychain group for \(bundleID)")
			return
		}
		let data = try PropertyListSerialization.data(fromPropertyList: result, format: .xml, options: 0)
		let url = _uniqueWorkDir.appendingPathComponent(UUID().uuidString).appendingPathExtension("plist")
		try data.write(to: url, options: .atomic)
		_options.appEntitlementsFile = url
	}

	private func _removeUnusedLanguages(in app: URL) {
		let preferred = Locale.preferredLanguages.flatMap { language -> [String] in
			let base = language.split(separator: "-").first.map(String.init) ?? language
			return [language.lowercased(), base.lowercased()]
		}
		let keep = Set(["base", "en", "english"] + preferred)
		guard let enumerator = _fileManager.enumerator(at: app, includingPropertiesForKeys: nil) else { return }
		var unused: [URL] = []
		for case let url as URL in enumerator where url.pathExtension == "lproj" {
			enumerator.skipDescendants()
			let name = url.deletingPathExtension().lastPathComponent.lowercased().replacingOccurrences(of: "_", with: "-")
			let base = name.split(separator: "-").first.map(String.init) ?? name
			if !keep.contains(name) && !keep.contains(base) { unused.append(url) }
		}
		for url in unused { try? _fileManager.removeItem(at: url) }
	}

	private func _removeWatchIfNeeded(for app: URL) async throws {
		let watchDir = app.appendingPathComponent("Watch")
		guard _fileManager.fileExists(atPath: watchDir.path) else { return }

		let contents = try _fileManager.contentsOfDirectory(at: watchDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])

		for app in contents where app.pathExtension == "app" {
			let infoPlist = app.appendingPathComponent("Info.plist")
			if !_fileManager.fileExists(atPath: infoPlist.path) {
				try? _fileManager.removeItem(at: app)
			}
		}
	}

	private func _removeFiles(for app: URL, from appendingComponent: [String]) async throws {
		let filesToRemove = appendingComponent.map {
			app.appendingPathComponent($0)
		}

		for url in filesToRemove {
			try _fileManager.removeFileIfNeeded(at: url)
		}
	}

	private func _inject(for app: URL, with options: Options) async throws {
		let handler = TweakHandler(app: app, options: options)
		try await handler.getInputFiles()
	}

	private func _locateMachosAndChangeToSDK26(for app: URL) async throws {
		if let url = Bundle(url: app)?.executableURL {
			LCPatchMachOForSDK26(url.path)
		}
	}

	private func _locateCodeSignatureDirectories(for app: URL) async throws -> [URL] {
		_enumerateFiles(at: app) { $0.hasSuffix("_CodeSignature") }
	}

	private func _locateMachosAndFixupArm64eSlice(for app: URL) async throws {
		let machoFiles = _enumerateFiles(at: app) {
			$0.hasSuffix(".dylib") || $0.hasSuffix(".framework")
		}

		for fileURL in machoFiles {
			switch fileURL.pathExtension {
			case "dylib":
				LCPatchMachOFixupARM64eSlice(fileURL.path)
			case "framework":
				if
					let bundle = Bundle(url: fileURL),
					let execURL = bundle.executableURL
				{
					LCPatchMachOFixupARM64eSlice(execURL.path)
				}
			default:
				continue
			}
		}
	}

	private func _mergeEntitlements(for app: URL, with options: Options) async throws {
		guard let appBinPath = Bundle(url: app)?.executableURL else {
			throw SigningFileHandlerError.appNotFound
		}

		guard
			let binaryProfile = LCGetMachOEntitlements(appBinPath.path),
			let binaryEntitlementsDict = (try? PropertyListSerialization.propertyList(
				from: binaryProfile,
				options: [],
				format: nil
			)) as? [String: Any]
		else {
			return
		}

		let override = _provisionOverride
		let provisionURL: URL? = await MainActor.run {
			override ?? self.appCertificate.flatMap { Storage.shared.getFile(.provision, from: $0) }
		}
		guard
			let provisionURL,
			let ourEntitlements = CertificateReader(provisionURL).decoded,
			let ourTeamIdentifier = ourEntitlements.TeamIdentifier.first
		else {
			return
		}
		let originalIdentifier = await MainActor.run { _app.identifier }
		let ourBundleIdentifer = options.appIdentifier ?? originalIdentifier

		var baseDictionary: [String: Any] = (ourEntitlements.Entitlements ?? [:]).mapValues { $0.value }
		let additionsDictionary: [String: Any] = binaryEntitlementsDict

		if let ourBundleIdentifer {
			func replaceWildcards(in value: Any, with newAppID: String) -> Any {
				if let stringValue = value as? String {
					return stringValue.replacingOccurrences(of: "*", with: newAppID)
				} else if let arrayValue = value as? [Any] {
					return arrayValue.map { replaceWildcards(in: $0, with: newAppID) }
				} else if let dictValue = value as? [String: Any] {
					return dictValue.mapValues { replaceWildcards(in: $0, with: newAppID) }
				} else if let anyCodable = value as? AnyCodable {
					let substituted = replaceWildcards(in: anyCodable.value, with: newAppID)
					return AnyCodable(substituted)
				}
				return value
			}

			baseDictionary = baseDictionary.reduce(into: [:]) { result, entry in
				let (key, value) = entry

				if
					key == "com.apple.developer.associated-domains" ||
					key == "application.identifier"
				{
					result[key] = value
					return
				}

				result[key] = replaceWildcards(
					in: value,
					with: ourBundleIdentifer
				)
			}
		}

		if let keychainGroups = additionsDictionary["keychain-access-groups"] as? [Any] {
			baseDictionary["keychain-access-groups"] = keychainGroups
		}

		let regex = try NSRegularExpression(pattern: "^[A-Z0-9]{10}\\.")

		if let groups = baseDictionary["keychain-access-groups"] as? [String] {
			let validGroups = groups.filter { group in
				let range = NSRange(location: 0, length: group.utf16.count)
				return regex.firstMatch(in: group, options: [], range: range) != nil
			}

			let updatedGroups = validGroups.map { group -> String in
				let range = NSRange(location: 0, length: group.utf16.count)
				if regex.firstMatch(in: group, options: [], range: range) != nil && group.count >= 11 {
					let suffix = group.suffix(from: group.index(group.startIndex, offsetBy: 11))
					return "\(ourTeamIdentifier).\(suffix)"
				}
				return group
			}

			baseDictionary["keychain-access-groups"] = updatedGroups
		}

		let plistData = try PropertyListSerialization.data(
			fromPropertyList: baseDictionary,
			format: .xml,
			options: 0
		)

		let tempEntitlementsURL = _uniqueWorkDir
			.appendingPathComponent(UUID().uuidString)
			.appendingPathExtension("plist")

		try plistData.write(to: tempEntitlementsURL, options: .atomic)

		_options.appEntitlementsFile = tempEntitlementsURL
	}

	private func _enumerateFiles(at base: URL, where predicate: (String) -> Bool) -> [URL] {
		guard let fileEnum = _fileManager.enumerator(atPath: base.path) else {
			return []
		}

		var results: [URL] = []

		while let file = fileEnum.nextObject() as? String {
			if predicate(file) {
				results.append(base.appendingPathComponent(file))
			}
		}

		return results
	}
}

enum SigningFileHandlerError: Error, LocalizedError {
	case appNotFound
	case infoPlistNotFound
	case missingCertifcate
	case disinjectFailed
	case signFailed
	case certificateExpired(Date)
	case certificateRevoked
	case certificateFilesMissing
	case tweakMissing(String)

	var errorDescription: String? {
		switch self {
		case .appNotFound: "Quill couldn't find the app inside this file. The IPA may be damaged, so try downloading it again."
		case .infoPlistNotFound: "This app is missing its Info.plist, so it can't be signed. Try a different copy of the IPA."
		case .missingCertifcate: "No certificate is selected. Add or pick one in Settings → Certificates."
		case .disinjectFailed: "Quill couldn't remove the selected tweaks or libraries from this app. Try signing without removing them."
		case .signFailed: "Signing didn't finish. This usually means the certificate's password is wrong or the provisioning profile doesn't belong to the certificate. Try importing the certificate again."
		case .certificateExpired(let date): "This certificate expired on \(date.formatted(date: .abbreviated, time: .omitted)). Add a new certificate in Settings → Certificates."
		case .certificateRevoked: "Apple revoked this certificate, so apps signed with it won't open. Add a new certificate in Settings → Certificates."
		case .tweakMissing(let name): "The tweak \(name) is no longer saved on this device. Remove it under Tweaks and try again."
		case .certificateFilesMissing: "This certificate's files are missing. Delete it and import it again in Settings → Certificates."
		}
	}

	@MainActor
	static func check(_ certificate: CertificatePair?) throws {
		guard let certificate else { throw missingCertifcate }
		if certificate.revoked { throw certificateRevoked }
		// An Apple ID gets a new profile while signing, so a lapsed 7 days doesn't stop it.
		if let expiration = certificate.expiration, expiration < Date(), !AppleIDAccount.isAppleID(certificate) { throw certificateExpired(expiration) }
		guard
			Storage.shared.getFile(.certificate, from: certificate) != nil,
			AppleIDAccount.isAppleID(certificate) || Storage.shared.getFile(.provision, from: certificate) != nil
		else { throw certificateFilesMissing }
	}
}
