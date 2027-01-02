#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import Foundation
import IDevice
import IDeviceSwift

/// Reading and writing another app's files over the same tunnel Built-in JIT uses.
/// Every call blocks, so use it from a background thread.
extension JITTunnel {
	/// Installed apps whose files iOS will hand over.
	func appDataApps() throws -> [AppDataApp] {
		var client: OpaquePointer?
		try Self.check("Couldn't list your apps") {
			installation_proxy_connect_rsd(adapter, handshake, &client)
		}
		defer { if let client { installation_proxy_client_free(client) } }

		var result: UnsafeMutableRawPointer?
		var count = 0
		try Self.check("Couldn't list your apps") {
			installation_proxy_get_apps(client, "User", nil, 0, &result, &count)
		}
		guard let result else { return [] }

		let plists = result.bindMemory(to: UnsafeMutableRawPointer?.self, capacity: count)
		defer {
			for index in 0..<count { if let plist = plists[index] { plist_free(plist) } }
			idevice_data_free(result.assumingMemoryBound(to: UInt8.self), UInt(count * MemoryLayout<UnsafeMutableRawPointer?>.stride))
		}

		return (0..<count).compactMap { index -> AppDataApp? in
			guard
				let plist = plists[index],
				let info = Self.dictionary(from: plist),
				let bundleID = info["CFBundleIdentifier"] as? String,
				bundleID != Bundle.main.bundleIdentifier,
				let access = AppDataRules.access(for: info)
			else { return nil }
			let name = info["CFBundleDisplayName"] as? String ?? info["CFBundleName"] as? String ?? bundleID
			return AppDataApp(bundleID: bundleID, name: name, version: info["CFBundleShortVersionString"] as? String, access: access)
		}
		.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
	}

	/// A file connection into one app's container. The tunnel has to outlive it.
	func appFiles(of bundleID: String, access: AppDataRules.Access) throws -> AppFiles {
		var client: OpaquePointer?
		try Self.check("Couldn't open the app's files") {
			house_arrest_client_connect_rsd(adapter, handshake, &client)
		}
		guard let client else { throw JITError.device("Couldn't open the app's files") }

		// Vending takes ownership of the client, whether it works or not.
		var files: OpaquePointer?
		try Self.check("iOS wouldn't open this app's files") {
			access == .full
				? house_arrest_vend_container(client, bundleID, &files)
				: house_arrest_vend_documents(client, bundleID, &files)
		}
		guard let files else { throw JITError.device("iOS wouldn't open this app's files") }
		return AppFiles(client: files)
	}
}

/// Paths are relative to the app's container, such as `Documents/save.dat`.
final class AppFiles {
	struct Entry {
		let isDirectory: Bool
		let isFile: Bool
		let size: Int64
		let modified: Int64
	}

	private static let chunk = 1 << 20
	private let client: OpaquePointer

	init(client: OpaquePointer) { self.client = client }

	deinit { afc_client_free(client) }

	func list(_ path: String) throws -> [String] {
		var entries: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
		var count = 0
		try JITTunnel.check("Couldn't list \(path)") {
			afc_list_directory(client, "/" + path, &entries, &count)
		}
		guard let entries else { return [] }
		defer {
			for index in 0..<count { if let entry = entries[index] { idevice_string_free(entry) } }
			// The array ends with a NULL, which is part of the allocation.
			idevice_outer_slice_free(UnsafeMutableRawPointer(entries), UInt(count + 1))
		}
		return (0..<count)
			.compactMap { entries[$0].map { String(cString: $0) } }
			.filter { $0 != "." && $0 != ".." }
	}

	func info(_ path: String) throws -> Entry {
		var info = AfcFileInfo()
		try JITTunnel.check("Couldn't read \(path)") {
			afc_get_file_info(client, "/" + path, &info)
		}
		defer { afc_file_info_free(&info) }
		let type = info.st_ifmt.map { String(cString: $0) }
		return Entry(isDirectory: type == "S_IFDIR", isFile: type == "S_IFREG", size: Int64(info.size), modified: info.modified)
	}

	/// Copies a file off the app, a piece at a time so large saves don't fill memory.
	func download(_ path: String, to url: URL, onRead: (Int) -> Void = { _ in }) throws {
		var file: OpaquePointer?
		try JITTunnel.check("Couldn't open \(path)") {
			afc_file_open(client, "/" + path, AfcRdOnly, &file)
		}
		guard let file else { throw JITError.device("Couldn't open \(path)") }
		defer { if let error = afc_file_close(file) { idevice_error_free(error) } }

		guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
			throw CocoaError(.fileWriteUnknown)
		}
		let output = try FileHandle(forWritingTo: url)
		defer { try? output.close() }

		while true {
			var data: UnsafeMutablePointer<UInt8>?
			var length = 0
			try JITTunnel.check("Couldn't read \(path)") {
				afc_file_read(file, &data, UInt(Self.chunk), &length)
			}
			guard let data else { break }
			defer { afc_file_read_data_free(data, length) }
			if length == 0 { break }
			try output.write(contentsOf: Data(bytes: data, count: length))
			onRead(Int(length))
		}
	}

	/// Replaces the file on the app with the one at `url`.
	func upload(_ url: URL, to path: String) throws {
		let input = try FileHandle(forReadingFrom: url)
		defer { try? input.close() }

		var file: OpaquePointer?
		try JITTunnel.check("Couldn't write \(path)") {
			afc_file_open(client, "/" + path, AfcWrOnly, &file)
		}
		guard let file else { throw JITError.device("Couldn't write \(path)") }

		do {
			while let data = try input.read(upToCount: Self.chunk), !data.isEmpty {
				try data.withUnsafeBytes { bytes in
					try JITTunnel.check("Couldn't write \(path)") {
						afc_file_write(file, bytes.bindMemory(to: UInt8.self).baseAddress, data.count)
					}
				}
			}
		} catch {
			if let closeError = afc_file_close(file) { idevice_error_free(closeError) }
			throw error
		}
		try JITTunnel.check("Couldn't save \(path)") { afc_file_close(file) }
	}

	/// Does nothing when the folder is already there.
	func makeDirectory(_ path: String) {
		if let error = afc_make_directory(client, "/" + path) { idevice_error_free(error) }
	}

	func removeFile(_ path: String) throws {
		try JITTunnel.check("Couldn't delete \(path)") { afc_remove_path(client, "/" + path) }
	}

	/// Deletes a file or directory tree inside the app container.
	func remove(_ path: String) throws {
		try JITTunnel.check("Couldn't delete \(path)") {
			afc_remove_path_and_contents(client, "/" + path)
		}
	}

	/// Renames or moves a file or directory inside the app container.
	func rename(from source: String, to target: String) throws {
		try JITTunnel.check("Couldn't rename \(source)") {
			afc_rename_path(client, "/" + source, "/" + target)
		}
	}
}

#endif
