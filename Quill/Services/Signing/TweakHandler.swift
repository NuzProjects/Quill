// Copyright (c) 2024 Samara M (khcrysalis)

import Foundation
import Zsign
import OSLog

class TweakHandler {
	private let _fileManager = FileManager.default
	private var _urlsToInject: [URL] = []
	private var _directoriesToCheck: [URL] = []
	private var _injectedDylibNames: [String] = []
	private var _injectedDylibs: [URL] = []

	private let _app: URL
	private var _options: Options
	private var _urls: [URL]

	init(
		app: URL,
		options: Options = OptionsManager.shared.options
	) {
		self._app = app
		self._options = options
		self._urls = options.injectionFiles
	}

	private func _checkEllekit() throws {
		let frameworksPath = _app.appendingPathComponent("Frameworks").appendingPathComponent("CydiaSubstrate.framework")

		func addEllekit() throws {
			if let ellekitURL = Bundle.main.url(forResource: "ellekit", withExtension: "deb") {
				self._urls.insert(ellekitURL, at: 0)
			} else {
				Logger.misc.info("ellekit.deb not found in the app bundle")
			}

			try _fileManager.createDirectoryIfNeeded(at: _app.appendingPathComponent("Frameworks"))
		}
		if _fileManager.fileExists(atPath: frameworksPath.path) {
			if _options.experiment_replaceSubstrateWithEllekit {
				Logger.misc.info("Attempting to replace Substrate with ElleKit")
				try _fileManager.removeFileIfNeeded(at: frameworksPath)
				try addEllekit()
			} else {
				return
			}
		} else {
			guard !_urls.isEmpty else { return }
			try addEllekit()
		}
	}

	public func getInputFiles() async throws {
		Logger.misc.info("Attempting to inject")

		if !_options.experiment_replaceSubstrateWithEllekit {
			guard !_urls.isEmpty else { return }
		}

		try _checkEllekit()

		let baseTmpDir = _fileManager.temporaryDirectory.appendingPathComponent("QuillTweak_\(UUID().uuidString)")
		try _fileManager.createDirectoryIfNeeded(at: baseTmpDir)
		// Everything needed is in the app by the time this returns.
		defer { try? _fileManager.removeItem(at: baseTmpDir) }

		for url in _urls {
			switch url.pathExtension.lowercased() {
			case "dylib":
				try _handleDylib(at: url)
			case "deb":
				try await _handleDeb(at: url, baseTmpDir: baseTmpDir)
			default:
				Logger.misc.warning("Unsupported file type: \(url.lastPathComponent), skipping.")
			}
		}

		if !_directoriesToCheck.isEmpty {
			try _handleDirectories(at: _directoriesToCheck)
			if !_urlsToInject.isEmpty {
				try _handleExtractedDirectoryContents(at: _urlsToInject)
			}
		}

		if _options.injectIntoExtensions && !_injectedDylibNames.isEmpty {
			_injectIntoAllExtensions(dylibNames: _injectedDylibNames)
		}

		if _options.injectIntoWatch == true {
			try _injectIntoWatchApps()
		}
	}

	/// Puts the libraries built for watchOS into the watch app and its extensions. Others are left
	/// out, because a watch app won't open with an iPhone library in it.
	private func _injectIntoWatchApps() throws {
		let watch = _app.appendingPathComponent("Watch")
		let apps = ((try? _fileManager.contentsOfDirectory(at: watch, includingPropertiesForKeys: nil)) ?? [])
			.filter { $0.pathExtension == "app" }
		let libraries = _injectedDylibs.filter {
			(try? Data(contentsOf: $0, options: .mappedIfSafe)).map(MachOPlatform.supportsWatch) ?? false
		}
		guard !apps.isEmpty, !libraries.isEmpty else {
			Logger.misc.info("Nothing to inject into a watch app")
			return
		}

		for app in apps {
			let frameworks = app.appendingPathComponent("Frameworks")
			try _fileManager.createDirectoryIfNeeded(at: frameworks)
			let plugIns = (try? _fileManager.contentsOfDirectory(at: app.appendingPathComponent("PlugIns"), includingPropertiesForKeys: nil)) ?? []
			let targets = [(app, "@executable_path/Frameworks/")]
				+ plugIns.filter { $0.pathExtension == "appex" }.map { ($0, "@executable_path/../../Frameworks/") }

			for library in libraries {
				let copy = frameworks.appendingPathComponent(library.lastPathComponent)
				if !_fileManager.fileExists(atPath: copy.path) {
					try _fileManager.copyItem(at: library, to: copy)
				}
				for (bundle, prefix) in targets {
					guard let executable = Bundle(url: bundle)?.executableURL else { continue }
					_ = Zsign.injectDyLib(appExecutable: executable.path, with: prefix + library.lastPathComponent)
				}
			}
		}
	}

	private func _handleExtractedDirectoryContents(at urls: [URL]) throws {
		for url in urls {
			switch url.pathExtension.lowercased() {
			case "dylib":
				try _handleDylib(at: url)
			case "framework":
				let destinationURL = _app.appendingPathComponent("Frameworks").appendingPathComponent(url.lastPathComponent)
				try _fileManager.moveFileIfNeeded(from: url, to: destinationURL)
				try _handleDylib(framework: destinationURL)
			case "bundle":
				let destinationURL = _app.appendingPathComponent(url.lastPathComponent)
				try _fileManager.moveFileIfNeeded(from: url, to: destinationURL)
			default:
				Logger.misc.warning("Unsupported file type: \(url.lastPathComponent), skipping.")
			}
		}
	}

	private func _handleDylib(at url: URL) throws {
		var destinationURL = _app
		var injectFolder = _options.injectFolder

		if _options.injectFolder == .frameworks {
			destinationURL = destinationURL.appendingPathComponent("Frameworks")
		}

		if
			_options.injectPath == .rpath && _options.injectFolder == .frameworks
		{
			injectFolder = .root
		}

		destinationURL = destinationURL.appendingPathComponent(url.lastPathComponent)

		try _fileManager.createDirectoryIfNeeded(at: destinationURL.deletingLastPathComponent())
		if !_fileManager.fileExists(atPath: destinationURL.path) {
			try _fileManager.copyItem(at: url, to: destinationURL)
		}

		guard let appexe = Bundle(url: _app)?.executableURL else {
			return
		}

		_ = Zsign.changeDylibPath(
			appExecutable: destinationURL.path,
			for: "/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate",
			with: "@rpath/CydiaSubstrate.framework/CydiaSubstrate"
		)
		_ = Zsign.injectDyLib(
			appExecutable: appexe.path,
			with: "\(_options.injectPath.rawValue)\(injectFolder.rawValue)\(destinationURL.lastPathComponent)"
		)

		_injectedDylibNames.append(destinationURL.lastPathComponent)
		_injectedDylibs.append(destinationURL)
	}

	private func _handleDylib(framework: URL) throws {
		guard
			let fexe = Bundle(url: framework)?.executableURL,
			let appexe = Bundle(url: _app)?.executableURL
		else {
			return
		}

		_ = Zsign.changeDylibPath(
			appExecutable: fexe.path,
			for: "/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate",
			with: "@rpath/CydiaSubstrate.framework/CydiaSubstrate"
		)
		_ = Zsign.injectDyLib(
			appExecutable: appexe.path,
			with: "@executable_path/Frameworks/\(framework.lastPathComponent)/\(fexe.lastPathComponent)"
		)
	}

	private func _handleDeb(at url: URL, baseTmpDir: URL) async throws {
		let uniqueSubDir = baseTmpDir.appendingPathComponent(UUID().uuidString)
		try _fileManager.createDirectoryIfNeeded(at: uniqueSubDir)

		let handler = AR(with: url)
		let arFiles = try await handler.extract()

		for arFile in arFiles {
			let outputPath = uniqueSubDir.appendingPathComponent(arFile.name)
			try arFile.content.write(to: outputPath)

			if ["data.tar.lzma", "data.tar.gz", "data.tar.xz", "data.tar.bz2"].contains(arFile.name) {
				var fileToProcess = outputPath
				try extractFile(at: &fileToProcess)
				try extractFile(at: &fileToProcess)
				_directoriesToCheck.append(fileToProcess)
			}
		}
	}

	private func _handleDirectories(at urls: [URL]) throws {
		// Frameworks first, in a fixed order, so signing the same app twice gives the same result.
		for baseURL in urls {
			for root in ["Library", "var/jb/Library"] {
				let library = baseURL.appendingPathComponent(root)
				if let folder = _existingFolder("Frameworks", in: library) {
					_urlsToInject += try _locateFrameworkDirectories(in: folder)
				}
				if let folder = _existingFolder("MobileSubstrate/DynamicLibraries", in: library) {
					_urlsToInject += try _locateDylibFiles(in: folder)
				}
				if let folder = _existingFolder("Application Support", in: library) {
					try _searchForBundles(in: folder)
				}
			}
		}
	}

	private func _existingFolder(_ path: String, in library: URL) -> URL? {
		let folder = library.appendingPathComponent(path)
		guard _fileManager.fileExists(atPath: folder.path) else {
			Logger.misc.info("This tweak has no \(path)")
			return nil
		}
		return folder
	}

	private func _discoverAppExtensions() -> [URL] {
		var extensions: [URL] = []

		let plugInsPath = _app.appendingPathComponent("PlugIns")
		let extensionsPath = _app.appendingPathComponent("Extensions")

		for directory in [plugInsPath, extensionsPath] {
			guard _fileManager.fileExists(atPath: directory.path) else { continue }

			do {
				let contents = try _fileManager.contentsOfDirectory(
					at: directory,
					includingPropertiesForKeys: nil,
					options: [.skipsHiddenFiles]
				)

				let appexBundles = contents.filter { url in
					url.pathExtension.lowercased() == "appex" && url.hasDirectoryPath
				}

				extensions.append(contentsOf: appexBundles)
			} catch {
				Logger.misc.warning("Failed to enumerate \(directory.path): \(error.localizedDescription)")
			}
		}

		return extensions
	}

	private func _injectIntoExtension(extensionURL: URL, dylibName: String) {
		guard
			let extensionBundle = Bundle(url: extensionURL),
			let extensionExecutable = extensionBundle.executableURL
		else {
			Logger.misc.warning("Skipping \(extensionURL.lastPathComponent): couldn't read bundle")
			return
		}

		var injectFolder = _options.injectFolder
		if _options.injectPath == .rpath && _options.injectFolder == .frameworks {
			injectFolder = .root
		}

		let injectPath: String
		if _options.injectPath == .rpath {
			injectPath = "@rpath/\(dylibName)"
		} else {
			if injectFolder == .frameworks {
				injectPath = "@executable_path/../../Frameworks/\(dylibName)"
			} else {
				injectPath = "@executable_path/../../\(dylibName)"
			}
		}

		let success = Zsign.injectDyLib(
			appExecutable: extensionExecutable.path,
			with: injectPath
		)

		if success {
			Logger.misc.info("Injected \(dylibName) into extension: \(extensionURL.lastPathComponent)")
		} else {
			Logger.misc.warning("Failed to inject into extension: \(extensionURL.lastPathComponent)")
		}
	}

	private func _injectIntoAllExtensions(dylibNames: [String]) {
		let extensions = _discoverAppExtensions()

		guard !extensions.isEmpty else {
			Logger.misc.info("No app extensions found for injection")
			return
		}

		Logger.misc.info("Found \(extensions.count) app extension(s) for injection")

		for extensionURL in extensions {
			for dylibName in dylibNames {
				_injectIntoExtension(extensionURL: extensionURL, dylibName: dylibName)
			}
		}
	}
}

extension TweakHandler {
	/// The items in a folder with this extension, or all of them, leaving out links, which could point anywhere.
	private func _items(in folder: URL, withExtension pathExtension: String? = nil, options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles]) throws -> [URL] {
		try _fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: options).filter { url in
			guard pathExtension == nil || url.pathExtension.lowercased() == pathExtension else { return false }
			let attributes = try? _fileManager.attributesOfItem(atPath: url.path)
			return attributes?[.type] as? FileAttributeType != .typeSymbolicLink
		}
	}

	private func _searchForBundles(in directory: URL) throws {
		for folder in try _items(in: directory) where folder.hasDirectoryPath {
			if folder.pathExtension.lowercased() == "bundle" {
				_urlsToInject.append(folder)
			} else {
				try _searchForBundles(in: folder)
			}
		}
	}

	private func _locateDylibFiles(in directory: URL) throws -> [URL] {
		try _items(in: directory, withExtension: "dylib", options: [])
	}

	private func _locateFrameworkDirectories(in directory: URL) throws -> [URL] {
		try _items(in: directory, withExtension: "framework").filter(\.hasDirectoryPath)
	}
}

enum TweakHandlerError: Error {
	case unsupportedFileExtension(String)
	case decompressionFailed(String)
	case missingFile(String)
	case noAccess
	case unsafeArchiveEntry(String)
}
