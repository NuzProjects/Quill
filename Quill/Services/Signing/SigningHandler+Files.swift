import Foundation
import ZsignC
import OSLog

/// Files added to, changed in or removed from the app.
extension SigningHandler {
	func _removePresetFiles(for app: URL) throws {
		var files = [
			"_CodeSignature",
			"embedded.mobileprovision",
			"com.apple.WatchPlaceholder",
			"SignedByEsign"
		].map {
			app.appendingPathComponent($0)
		}

		files += _locateCodeSignatureDirectories(for: app)

		for file in files {
			try _fileManager.removeFileIfNeeded(at: file)
		}
	}

	/// Keeps app extensions unless the certificate is a free Apple ID one (unless explicitly kept) or the person turned some off.
	func _removeExtensionsIfNeeded(for app: URL) throws {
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
	func _removeDebugSymbols(in app: URL) {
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

	func _removeUnusedLanguages(in app: URL) {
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

	func _removeWatchIfNeeded(for app: URL) throws {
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

	func _removeFiles(for app: URL, from appendingComponent: [String]) throws {
		let filesToRemove = appendingComponent.map {
			app.appendingPathComponent($0)
		}

		for url in filesToRemove {
			try _fileManager.removeFileIfNeeded(at: url)
		}
	}

	func _inject(for app: URL, with options: Options) async throws {
		let handler = TweakHandler(app: app, options: options)
		try await handler.getInputFiles()
	}

	func _locateMachosAndChangeToSDK26(for app: URL) throws {
		if let url = Bundle(url: app)?.executableURL {
			LCPatchMachOForSDK26(url.path)
		}
	}

	private func _locateCodeSignatureDirectories(for app: URL) -> [URL] {
		_enumerateFiles(at: app) { $0.hasSuffix("_CodeSignature") }
	}

	func _locateMachosAndFixupArm64eSlice(for app: URL) throws {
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

	func _enumerateFiles(at base: URL, where predicate: (String) -> Bool) -> [URL] {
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
