#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import Foundation
import IDevice
import IDeviceSwift

/// A RemotePairing tunnel to this device over the loopback VPN, and what JIT needs from it.
/// Every call blocks, so use it from a background thread.
///
/// The connection steps follow StikDebug's StikJIT (MPL-2.0).
final class JITTunnel {
	private(set) var adapter: OpaquePointer?
	private(set) var handshake: OpaquePointer?

	init() throws {
		let path = HeartbeatManager.pairingFile()
		guard FileManager.default.fileExists(atPath: path) else { throw JITError.noPairingFile }

		let pairing = try Self.open("Couldn't read the pairing file") { rp_pairing_file_read(path, $0) }
		defer { rp_pairing_file_free(pairing) }

		var address = sockaddr_in()
		address.sin_family = sa_family_t(AF_INET)
		address.sin_port = HeartbeatManager.shared.port_rsd.bigEndian
		inet_pton(AF_INET, HeartbeatManager.shared.ipAddress, &address.sin_addr)

		let error = withUnsafePointer(to: &address) { pointer in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
				tunnel_create_rppairing(
					sa, socklen_t(MemoryLayout<sockaddr_in>.stride),
					"Quill-JIT", pairing, nil, nil,
					&adapter, &handshake
				)
			}
		}
		if let error {
			let detail = Self.consume(error)
			guard PairingRules.isRefusal(detail) else { throw JITError.unreachable(detail) }
			DevLog.shared.log(.warning, "Pairing refused: \(detail)", category: "Device")
			PairingHealth.noteRefused()
			throw JITError.pairingRefused
		}
		guard adapter != nil, handshake != nil else { throw JITError.unreachable("No tunnel") }
		PairingHealth.noteWorking()
	}

	deinit {
		if let handshake { rsd_handshake_free(handshake) }
		if let adapter { adapter_free(adapter) }
	}

	// MARK: - Errors

	static func consume(_ error: UnsafeMutablePointer<IdeviceFfiError>) -> String {
		defer { idevice_error_free(error) }
		let message = error.pointee.message.map { String(cString: $0) } ?? "Unknown error"
		return "\(message) (\(error.pointee.code))"
	}

	static func check(_ what: String, _ call: () -> UnsafeMutablePointer<IdeviceFfiError>?) throws {
		if let error = call() {
			throw JITError.device("\(what): \(consume(error))")
		}
	}

	/// Opens one of the device's services. The caller frees it.
	static func open(
		_ what: String,
		_ call: (UnsafeMutablePointer<OpaquePointer?>) -> UnsafeMutablePointer<IdeviceFfiError>?
	) throws -> OpaquePointer {
		var service: OpaquePointer?
		if let error = call(&service) {
			throw JITError.device("\(what): \(consume(error))")
		}
		guard let service else { throw JITError.device("\(what).") }
		return service
	}

	// MARK: - Apps

	/// What iOS says about each installed app, in Info.plist form.
	/// - Parameter type: "User" for apps the person installed, or nil for all of them.
	func listApps(type: String?) throws -> [[String: Any]] {
		let client = try Self.open("Couldn't list your apps") { installation_proxy_connect_rsd(adapter, handshake, $0) }
		defer { installation_proxy_client_free(client) }

		var result: UnsafeMutableRawPointer?
		var count = 0
		try Self.check("Couldn't list your apps") {
			installation_proxy_get_apps(client, type, nil, 0, &result, &count)
		}
		guard let result else { return [] }

		let plists = result.bindMemory(to: UnsafeMutableRawPointer?.self, capacity: count)
		defer {
			for index in 0..<count { if let plist = plists[index] { plist_free(plist) } }
			idevice_data_free(result.assumingMemoryBound(to: UInt8.self), UInt(count * MemoryLayout<UnsafeMutableRawPointer?>.stride))
		}
		return (0..<count).compactMap { plists[$0].flatMap(Self.dictionary(from:)) }
	}

	static func appName(from info: [String: Any]) -> String? {
		info["CFBundleDisplayName"] as? String ?? info["CFBundleName"] as? String
	}

	/// User apps signed with `get-task-allow`, the only ones a debugger can attach to.
	func debuggableApps() throws -> [JITApp] {
		try listApps(type: "User").compactMap { info -> JITApp? in
			guard
				let bundleID = info["CFBundleIdentifier"] as? String,
				bundleID != Bundle.main.bundleIdentifier,
				(info["Entitlements"] as? [String: Any])?["get-task-allow"] as? Bool == true
			else { return nil }
			return JITApp(bundleID: bundleID, name: Self.appName(from: info) ?? bundleID)
		}
		.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
	}

	static func dictionary(from plist: UnsafeMutableRawPointer) -> [String: Any]? {
		propertyList(from: plist) as? [String: Any]
	}

	static func propertyList(from plist: UnsafeMutableRawPointer) -> Any? {
		var xml: UnsafeMutablePointer<CChar>?
		var length: UInt32 = 0
		plist_to_xml(plist, &xml, &length)
		guard let xml else { return nil }
		defer { plist_mem_free(xml) }
		let data = Data(bytes: xml, count: Int(length))
		return try? PropertyListSerialization.propertyList(from: data, format: nil)
	}

	// MARK: - Developer disk image

	func isDiskImageMounted() throws -> Bool {
		if JITDiskImage.usesCryptex {
			var installed: UnsafeMutablePointer<InstalledCryptexC>?
			if let error = cryptexd_installed_ddi(adapter, handshake, &installed) {
				idevice_error_free(error)
			} else if installed != nil {
				cryptexd_free_installed_cryptex(installed)
				return true
			}
		}

		let client = try Self.open("Couldn't check the developer disk image") { image_mounter_connect_rsd(adapter, handshake, $0) }
		defer { image_mounter_free(client) }

		var devices: UnsafeMutablePointer<plist_t?>?
		var count = 0
		try Self.check("Couldn't check the developer disk image") {
			image_mounter_copy_devices(client, &devices, &count)
		}
		if let devices {
			for index in 0..<count { if let device = devices[index] { plist_free(device) } }
			idevice_data_free(
				UnsafeMutableRawPointer(devices).assumingMemoryBound(to: UInt8.self),
				UInt(count * MemoryLayout<plist_t?>.stride)
			)
		}
		return count > 0
	}

	func mountDiskImage() throws {
		if JITDiskImage.usesCryptex {
			let assets = try Self.open("Couldn't read the disk image") { cryptex1_assets_load(JITDiskImage.directory.path, $0) }
			defer { cryptex1_assets_free(assets) }
			try Self.check("Couldn't install the disk image") {
				cryptexd_install_ddi(adapter, handshake, assets, nil)
			}
			return
		}

		let image = try Data(contentsOf: JITDiskImage.file("Image.dmg"), options: .mappedIfSafe)
		let trustCache = try Data(contentsOf: JITDiskImage.file("Image.dmg.trustcache"))
		let manifest = try Data(contentsOf: JITDiskImage.file("BuildManifest.plist"))
		let chipID = try uniqueChipID()

		let client = try Self.open("Couldn't mount the disk image") { image_mounter_connect_rsd(adapter, handshake, $0) }
		defer { image_mounter_free(client) }

		try Self.check("Couldn't mount the disk image") {
			image.withUnsafeBytes { imageBytes in
				trustCache.withUnsafeBytes { trustBytes in
					manifest.withUnsafeBytes { manifestBytes in
						image_mounter_mount_personalized_rsd(
							client, adapter, handshake,
							imageBytes.bindMemory(to: UInt8.self).baseAddress, image.count,
							trustBytes.bindMemory(to: UInt8.self).baseAddress, trustCache.count,
							manifestBytes.bindMemory(to: UInt8.self).baseAddress, manifest.count,
							nil, chipID
						)
					}
				}
			}
		}
	}

	private func uniqueChipID() throws -> UInt64 {
		let client = try Self.open("Couldn't read the device ID") { lockdownd_connect_rsd(adapter, handshake, $0) }
		defer { lockdownd_client_free(client) }

		var plist: plist_t?
		try Self.check("Couldn't read the device ID") {
			lockdownd_get_value(client, "UniqueChipID", nil, &plist)
		}
		guard let plist else { throw JITError.diskImage("The device didn't return its chip ID.") }
		defer { plist_free(plist) }

		var value: UInt64 = 0
		plist_get_uint_val(plist, &value)
		return value
	}
}

#endif
