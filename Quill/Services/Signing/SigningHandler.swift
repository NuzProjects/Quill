import Foundation
import ZsignC
import UIKit
import OSLog

final class SigningHandler: NSObject {
	let _fileManager = FileManager.default
	let _uuid = UUID().uuidString
	var resultUUID: String { _uuid }
	private var _movedAppPath: URL?
	private let progressID: UUID?
	var _app: AppInfoPresentable
	var _options: Options
	let _uniqueWorkDir: URL
	var appIcon: UIImage?
	var appCertificate: CertificatePair?
	var _provisionOverride: URL?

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
			try _modifyPluginIdentifiers(old: oldIdentifier, new: identifier, for: movedAppPath)
		}

		try _applyOptions(_options, to: infoDictionary, of: movedAppPath)

		if let icon = appIcon {
			try _replaceIcon(in: infoDictionary, with: icon, to: movedAppPath)
		} else if _options.fixWhiteIcon == true {
			try _useLooseIcons(in: infoDictionary, app: movedAppPath)
		}

		if let name = _options.appName {
			try _modifyLocalesForName(name, for: movedAppPath)
		}

		if !_options.removeFiles.isEmpty {
			try _removeFiles(for: movedAppPath, from: _options.removeFiles)
		}

		try _removePresetFiles(for: movedAppPath)
		try _removeWatchIfNeeded(for: movedAppPath)

		if _options.removeWatchApp {
			try? _fileManager.removeItem(at: movedAppPath.appendingPathComponent("Watch"))
		}

		if _options.removeUnusedLanguages {
			_removeUnusedLanguages(in: movedAppPath)
		}

		if _options.experiment_supportLiquidGlass {
			try _locateMachosAndChangeToSDK26(for: movedAppPath)
		}

		let tweaks = TweakFiles.resolve(_options.injectionFiles)
		if let name = tweaks.missing.first {
			throw SigningFileHandlerError.tweakMissing(name)
		}
		_options.injectionFiles = tweaks.found

		if _options.experiment_replaceSubstrateWithEllekit || !_options.injectionFiles.isEmpty {
			try await _inject(for: movedAppPath, with: _options)
		}

		try _locateMachosAndFixupArm64eSlice(for: movedAppPath)

		if _options.stripDebugSymbols {
			_removeDebugSymbols(in: movedAppPath)
		}

		try _removeExtensionsIfNeeded(for: movedAppPath)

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
		} else if _options.signingOption != .onlyModify {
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

		var destinationURL = _fileManager.signed(_uuid)

		try _fileManager.createDirectoryIfNeeded(at: destinationURL)

		destinationURL = destinationURL.appendingPathComponent(movedAppPath.lastPathComponent)

		try _fileManager.moveItem(at: movedAppPath, to: destinationURL)
		Logger.misc.info("[\(self._uuid)] Moved App to: \(destinationURL.path)")

		try? _fileManager.removeItem(at: _uniqueWorkDir)
	}

	func addToDatabase() async throws {
		let directory = _fileManager.signed(_uuid)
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

	func clean() async throws {
		try _fileManager.removeFileIfNeeded(at: _uniqueWorkDir)
	}
}
