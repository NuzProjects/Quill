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

		var pairing: OpaquePointer?
		try Self.check("Couldn't read the pairing file") {
			rp_pairing_file_read(path, &pairing)
		}
		defer { if let pairing { rp_pairing_file_free(pairing) } }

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

	// MARK: - Apps

	/// User apps signed with `get-task-allow`, the only ones a debugger can attach to.
	func debuggableApps() throws -> [JITApp] {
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

		return (0..<count).compactMap { index -> JITApp? in
			guard
				let plist = plists[index],
				let info = Self.dictionary(from: plist),
				let bundleID = info["CFBundleIdentifier"] as? String,
				bundleID != Bundle.main.bundleIdentifier,
				(info["Entitlements"] as? [String: Any])?["get-task-allow"] as? Bool == true
			else { return nil }
			let name = info["CFBundleDisplayName"] as? String ?? info["CFBundleName"] as? String ?? bundleID
			return JITApp(bundleID: bundleID, name: name)
		}
		.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
	}

	static func dictionary(from plist: UnsafeMutableRawPointer) -> [String: Any]? {
		var xml: UnsafeMutablePointer<CChar>?
		var length: UInt32 = 0
		plist_to_xml(plist, &xml, &length)
		guard let xml else { return nil }
		defer { plist_mem_free(xml) }
		let data = Data(bytes: xml, count: Int(length))
		return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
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

		var client: OpaquePointer?
		try Self.check("Couldn't check the developer disk image") {
			image_mounter_connect_rsd(adapter, handshake, &client)
		}
		defer { if let client { image_mounter_free(client) } }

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
			var assets: OpaquePointer?
			try Self.check("Couldn't read the disk image") {
				cryptex1_assets_load(JITDiskImage.directory.path, &assets)
			}
			defer { if let assets { cryptex1_assets_free(assets) } }
			try Self.check("Couldn't install the disk image") {
				cryptexd_install_ddi(adapter, handshake, assets, nil)
			}
			return
		}

		let image = try Data(contentsOf: JITDiskImage.file("Image.dmg"), options: .mappedIfSafe)
		let trustCache = try Data(contentsOf: JITDiskImage.file("Image.dmg.trustcache"))
		let manifest = try Data(contentsOf: JITDiskImage.file("BuildManifest.plist"))
		let chipID = try uniqueChipID()

		var client: OpaquePointer?
		try Self.check("Couldn't mount the disk image") {
			image_mounter_connect_rsd(adapter, handshake, &client)
		}
		defer { if let client { image_mounter_free(client) } }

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
		var client: OpaquePointer?
		try Self.check("Couldn't read the device ID") {
			lockdownd_connect_rsd(adapter, handshake, &client)
		}
		defer { if let client { lockdownd_client_free(client) } }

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
