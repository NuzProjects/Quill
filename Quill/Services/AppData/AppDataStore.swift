import Foundation
import UIKit
import IDeviceSwift
import Zip

/// An installed app whose files can be backed up.
struct AppDataApp: Identifiable, Hashable {
	let bundleID: String
	let name: String
	let version: String?
	let access: AppDataRules.Access

	var id: String { bundleID }
}

/// A backup Quill has on hand: a zip, with its manifest kept beside it so listing stays quick.
struct AppDataBackup: Identifiable, Equatable {
	let url: URL
	let manifest: AppDataRules.Manifest

	var id: String { url.lastPathComponent }
}

enum AppDataError: LocalizedError {
	case notABackup
	case empty
	case incomplete(restored: Int, total: Int, reason: String)

	var errorDescription: String? {
		switch self {
		case .notABackup:
			return String.localized("This file isn't a Quill app data backup.")
		case .empty:
			return String.localized("This app has no files to back up yet. Open it once, then try again.")
		case .incomplete(let restored, let total, let reason):
			return String.localized("Restored %lld of %lld files.", arguments: Int64(restored), Int64(total)) + "\n\n" + reason
		}
	}
}

/// Backups live in Documents, so they survive deleting the app they came from and show up in Files.
enum AppDataStore {
	static var folder: URL { URL.documentsDirectory.appendingPathComponent("AppData", isDirectory: true) }

	private static let manifestName = "manifest.json"
	private static let dataName = "data"

	static func backups() -> [AppDataBackup] {
		let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
		return files
			.filter { $0.pathExtension == "zip" }
			.compactMap { url in
				guard
					let data = try? Data(contentsOf: _sidecar(of: url)),
					let manifest = try? JSONDecoder().decode(AppDataRules.Manifest.self, from: data)
				else { return nil }
				return AppDataBackup(url: url, manifest: manifest)
			}
			.sorted { $0.manifest.date > $1.manifest.date }
	}

	static func delete(_ backup: AppDataBackup) throws {
		try FileManager.default.removeItem(at: backup.url)
		try? FileManager.default.removeItem(at: _sidecar(of: backup.url))
	}

	/// Adds a backup file from somewhere else, such as one saved on an old phone.
	static func importBackup(_ source: URL) throws {
		let scoped = source.startAccessingSecurityScopedResource()
		defer { if scoped { source.stopAccessingSecurityScopedResource() } }

		let work = try _workFolder()
		defer { try? FileManager.default.removeItem(at: work) }

		let zip = work.appendingPathComponent("import.zip")
		try FileManager.default.copyItem(at: source, to: zip)
		let manifest = try _unpack(zip, into: work.appendingPathComponent("unpacked"))
		try _keep(zip, manifest: manifest)
	}

	private static func _sidecar(of zip: URL) -> URL {
		zip.deletingPathExtension().appendingPathExtension("json")
	}

	private static func _workFolder() throws -> URL {
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("AppData-\(UUID().uuidString)", isDirectory: true)
		try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
		return url
	}

	private static func _keep(_ zip: URL, manifest: AppDataRules.Manifest) throws {
		let manager = FileManager.default
		try manager.createDirectory(at: folder, withIntermediateDirectories: true)

		let name = AppDataRules.fileName(appName: manifest.name, date: manifest.date)
		var destination = folder.appendingPathComponent(name).appendingPathExtension("zip")
		var number = 2
		while manager.fileExists(atPath: destination.path) {
			destination = folder.appendingPathComponent("\(name) (\(number))").appendingPathExtension("zip")
			number += 1
		}
		try manager.moveItem(at: zip, to: destination)
		try JSONEncoder().encode(manifest).write(to: _sidecar(of: destination), options: .atomic)
	}

	private static func _unpack(_ zip: URL, into destination: URL) throws -> AppDataRules.Manifest {
		do {
			try Zip.unzipFile(zip, destination: destination, overwrite: true, password: nil)
			let data = try Data(contentsOf: destination.appendingPathComponent(manifestName))
			return try JSONDecoder().decode(AppDataRules.Manifest.self, from: data)
		} catch {
			throw AppDataError.notABackup
		}
	}
}

#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
extension AppDataStore {
	/// Copies the app's files off the device into a new backup. Returns how many files couldn't be read.
	static func backUp(_ app: AppDataApp, progress: (String) -> Void) throws -> Int {
		let tunnel = try JITTunnel()
		return try withExtendedLifetime(tunnel) {
			let files = try tunnel.appFiles(of: app.bundleID, access: app.access)
			let work = try _workFolder()
			defer { try? FileManager.default.removeItem(at: work) }
			let data = work.appendingPathComponent(dataName, isDirectory: true)
			try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)

			var count = 0
			var bytes: Int64 = 0
			var unreadable = 0
			// A dropped connection fails every file after it, so give up rather than save a broken backup.
			var failuresInARow = 0

			var pending = app.access.roots
			while let path = pending.popLast() {
				do {
					let entry = try files.info(path)
					let local = data.appendingPathComponent(path)
					if entry.isDirectory {
						try FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
						pending += try files.list(path)
							.map { path + "/" + $0 }
							.filter { AppDataRules.includes($0, access: app.access) }
					} else if entry.isFile {
						try FileManager.default.createDirectory(at: local.deletingLastPathComponent(), withIntermediateDirectories: true)
						try files.download(path, to: local)
						count += 1
						bytes += entry.size
						progress(String.localized("Copied %lld files", arguments: Int64(count)))
					}
					failuresInARow = 0
				} catch let error as JITError {
					unreadable += 1
					failuresInARow += 1
					try? FileManager.default.removeItem(at: data.appendingPathComponent(path))
					DevLog.shared.error(error, while: "Backing up a file", category: "App Data")
					if failuresInARow >= 10 { throw error }
				}
			}
			guard count > 0 else { throw AppDataError.empty }

			progress(String.localized("Compressing…"))
			let manifest = AppDataRules.Manifest(
				bundleID: app.bundleID, name: app.name, version: app.version,
				access: app.access, date: Date(), fileCount: count, byteCount: bytes
			)
			let manifestURL = work.appendingPathComponent(manifestName)
			try JSONEncoder().encode(manifest).write(to: manifestURL)
			let zip = work.appendingPathComponent("backup.zip")
			try Zip.zipFiles(paths: [manifestURL, data], zipFilePath: zip, password: nil, compression: .BestSpeed, progress: nil)
			try _keep(zip, manifest: manifest)
			return unreadable
		}
	}

	/// Writes a backup's files into `app`. Files the backup doesn't have are left alone.
	static func restore(_ backup: AppDataBackup, into app: AppDataApp, progress: (String) -> Void) throws {
		progress(String.localized("Unpacking…"))
		let work = try _workFolder()
		defer { try? FileManager.default.removeItem(at: work) }
		_ = try _unpack(backup.url, into: work)

		let data = work.appendingPathComponent(dataName, isDirectory: true).resolvingSymlinksInPath()
		let keys: [URLResourceKey] = [.isRegularFileKey]
		var found: [(path: String, url: URL)] = []
		let enumerator = FileManager.default.enumerator(at: data, includingPropertiesForKeys: keys)
		while let url = enumerator?.nextObject() as? URL {
			guard try url.resourceValues(forKeys: Set(keys)).isRegularFile == true else { continue }
			let resolved = url.resolvingSymlinksInPath().path
			guard resolved.hasPrefix(data.path + "/") else { continue }
			let path = String(resolved.dropFirst(data.path.count + 1))
			if AppDataRules.includes(path, access: app.access) { found.append((path, url)) }
		}
		guard !found.isEmpty else { throw AppDataError.notABackup }

		let tunnel = try JITTunnel()
		try withExtendedLifetime(tunnel) {
			let files = try tunnel.appFiles(of: app.bundleID, access: app.access)
			var made = Set<String>()
			for (index, file) in found.enumerated() {
				for parent in AppDataRules.parents(of: file.path) where made.insert(parent).inserted {
					files.makeDirectory(parent)
				}
				do {
					try files.upload(file.url, to: file.path)
				} catch {
					throw AppDataError.incomplete(restored: index, total: found.count, reason: error.localizedDescription)
				}
				progress(String.localized("Restored %lld of %lld files.", arguments: Int64(index + 1), Int64(found.count)))
			}
		}
	}
}
#endif
