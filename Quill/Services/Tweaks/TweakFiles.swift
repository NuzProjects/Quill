import Foundation

/// A tweak kept on this device, so it can be injected again.
struct SavedTweak: Codable, Identifiable, Hashable {
	let id: String
	var name: String
	var fileName: String
	var version: String?
	/// Set for tweaks downloaded from a source, so Quill can look for newer versions.
	var sourceID: String?
	var packageID: String?
	var added: Date

	var url: URL { TweakFiles.root.appendingPathComponent(id, isDirectory: true).appendingPathComponent(fileName) }
}

/// The saved tweaks on disk: one folder per tweak with its file and an info.json.
/// Living in Documents, they're part of Quill's backups.
enum TweakFiles {
	static var root: URL { URL.documentsDirectory.appendingPathComponent("Quill/Tweaks", isDirectory: true) }
	private static let _memoryKey = "Quill.appTweaks"

	static func all() -> [SavedTweak] {
		let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
		return folders.compactMap { _read($0.lastPathComponent) }
			.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
	}

	private static func _read(_ id: String) -> SavedTweak? {
		let info = root.appendingPathComponent(id, isDirectory: true).appendingPathComponent("info.json")
		guard let data = try? Data(contentsOf: info), let tweak = try? JSONDecoder().decode(SavedTweak.self, from: data),
			  tweak.id == id, FileManager.default.fileExists(atPath: tweak.url.path) else { return nil }
		return tweak
	}

	/// Saves a copy of a tweak file. A file that's already saved isn't copied again, and a
	/// new version of a source's tweak replaces the old one.
	@discardableResult
	static func save(
		_ file: URL,
		name: String? = nil,
		version: String? = nil,
		sourceID: String? = nil,
		packageID: String? = nil
	) throws -> SavedTweak {
		let manager = FileManager.default
		if let id = TweakRules.libraryID(fromPath: file.path), let saved = _read(id), sourceID == nil { return saved }

		let saved = all()
		var tweak: SavedTweak
		if let sourceID, let existing = saved.first(where: { $0.sourceID == sourceID && $0.packageID == packageID }) {
			tweak = existing
		} else if sourceID == nil, let same = saved.first(where: { $0.fileName == file.lastPathComponent && manager.contentsEqual(atPath: $0.url.path, andPath: file.path) }) {
			return same
		} else {
			tweak = SavedTweak(
				id: UUID().uuidString,
				name: name ?? file.deletingPathExtension().lastPathComponent,
				fileName: file.lastPathComponent,
				added: Date()
			)
		}

		let folder = root.appendingPathComponent(tweak.id, isDirectory: true)
		try manager.createDirectory(at: folder, withIntermediateDirectories: true)
		let previous = tweak.url
		tweak.fileName = file.lastPathComponent
		tweak.name = name ?? tweak.name
		tweak.version = version
		tweak.sourceID = sourceID
		tweak.packageID = packageID
		// Copy next to the target first, so a failed copy can't destroy the saved tweak.
		let staging = folder.appendingPathComponent("incoming-" + UUID().uuidString)
		try manager.copyItem(at: file, to: staging)
		try? manager.removeItem(at: previous)
		try? manager.removeItem(at: tweak.url)
		try manager.moveItem(at: staging, to: tweak.url)
		try JSONEncoder().encode(tweak).write(to: folder.appendingPathComponent("info.json"), options: .atomic)
		return tweak
	}

	static func delete(_ tweak: SavedTweak) {
		try? FileManager.default.removeItem(at: root.appendingPathComponent(tweak.id, isDirectory: true))
	}

	/// Where each file is now. Saved tweaks are found by their ID, so this still works
	/// after a tweak was updated or Quill's folder moved.
	static func resolve(_ files: [URL]) -> (found: [URL], missing: [String]) {
		var found: [URL] = [], missing: [String] = []
		for file in files {
			if let id = TweakRules.libraryID(fromPath: file.path), let tweak = _read(id) { found.append(tweak.url) }
			else if FileManager.default.fileExists(atPath: file.path) { found.append(file) }
			else { missing.append(file.lastPathComponent) }
		}
		return (found, missing)
	}

	// MARK: - Which tweaks go with which app

	private static var _memory: [String: [String]] {
		UserDefaults.standard.dictionary(forKey: _memoryKey) as? [String: [String]] ?? [:]
	}

	/// The tweaks last injected into this app, or nil if Quill never injected any.
	static func remembered(for identifier: String?) -> (found: [URL], deleted: Int)? {
		guard let identifier, let ids = _memory[identifier] else { return nil }
		let found = ids.compactMap { _read($0)?.url }
		return (found, ids.count - found.count)
	}

	static func remember(_ files: [URL], for identifier: String?, inputWasSigned: Bool) {
		guard let identifier else { return }
		var memory = _memory
		memory[identifier] = TweakRules.remembered(
			previous: memory[identifier],
			chosen: files.compactMap { TweakRules.libraryID(fromPath: $0.path) },
			inputWasSigned: inputWasSigned
		)
		UserDefaults.standard.set(memory, forKey: _memoryKey)
	}
}
