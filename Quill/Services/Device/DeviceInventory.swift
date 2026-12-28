import Foundation
import IDeviceSwift
#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
import IDevice
#endif

/// What's installed on this device, read over the same tunnel Built-in JIT uses.
struct DeviceInventory {
	var apps: [DeviceAppRules.App]
	var profiles: [DeviceAppRules.Profile]
}

@MainActor
final class MyPhoneModel: ObservableObject {
	@Published private(set) var apps: [DeviceAppRules.App] = []
	@Published private(set) var expirations: [String: Date] = [:]
	@Published private(set) var unused: [DeviceAppRules.Profile] = []
	@Published private(set) var icons: [String: Data] = [:]
	@Published private(set) var isLoading = false
	@Published private(set) var isWorking = false
	@Published private(set) var hasLoaded = false
	@Published private(set) var loadError: String?
	@Published var failure: String?
	@Published var appToDelete: DeviceAppRules.App?
	@Published var isConfirmingProfiles = false
	@Published var isImportingPairing = false
	@Published var isSettingUpVPN = false
	@Published var isPairing = false
	/// No pairing file has been imported yet, so there's nothing to retry.
	@Published private(set) var needsPairing = false
	/// The device turned down the pairing file, so trying again won't help.
	@Published private(set) var needsPairingAgain = false
	/// The VPN's tunnel isn't answering, so nothing can be read until it's turned on.
	@Published private(set) var isVPNOff = false
	/// No VPN is switched on at all, which is known without trying to reach the device.
	@Published private(set) var isVPNMissing = false
	/// Reading may not work over cellular, even with the VPN on and the phone paired.
	@Published private(set) var isOffWiFi = false

	func load() async {
		guard !isLoading else { return }
		isLoading = true
		defer { isLoading = false }
		needsPairing = !FileManager.default.fileExists(atPath: HeartbeatManager.pairingFile())
		isOffWiFi = !OnDevicePairing.isOnWiFi
		isVPNMissing = !needsPairing && JITAvailability.isSupported && !VPNConnector.isVPNOn()
		if isVPNMissing {
			// WireGuard connects to Quill, so be listening for when it's turned on.
			LoopbackVPN.shared.startIfEnabled()
			isVPNOff = true
			needsPairingAgain = false
			loadError = Self._vpnOffMessage
			// With Auto-VPN, connecting below opens LocalDevVPN. Otherwise there is nothing
			// to wait for, and the screen reloads once a VPN comes up.
			if !(VPNConnector.isEnabled && VPNConnector.isLocalDevVPNInstalled) { return }
		}
		// Say the VPN is off right away. Connecting below still waits for it, so the list
		// comes up by itself if it's turned on in the meantime.
		if !isVPNMissing, !needsPairing, JITAvailability.isSupported {
			isVPNOff = await Self._isTunnelDown()
			if isVPNOff {
				loadError = isOffWiFi ? Self._offWiFiMessage : Self._vpnOffMessage
				needsPairingAgain = false
			}
		} else {
			isVPNOff = isVPNMissing
		}
		do {
			try await _prepare()
			#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
			let inventory = try await Self.background { try JITTunnel().inventory() }
			apps = inventory.apps
				.filter { DeviceAppRules.isSideloaded($0, profiles: inventory.profiles) }
				.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
			expirations = apps.reduce(into: [:]) {
				$0[$1.bundleID] = DeviceAppRules.expiration(of: $1, in: inventory.profiles)
			}
			unused = DeviceAppRules.unusedProfiles(inventory.profiles, apps: inventory.apps, now: Date())
			hasLoaded = true
			isVPNOff = false
			isVPNMissing = false
			loadError = nil
			needsPairingAgain = false
			// Separate, so a reload after a delete doesn't wait for icons.
			Task { await _loadIcons() }
			#endif
		} catch {
			DevLog.shared.error(error, while: "Reading installed apps", category: "My iPhone")
			loadError = error.localizedDescription
			if case JITError.pairingRefused = error { needsPairingAgain = true } else { needsPairingAgain = false }
			// The tunnel may have come up and then something else failed.
			if needsPairingAgain {
				isVPNOff = false
			} else if isVPNOff {
				isVPNOff = await Self._isTunnelDown()
			}
			if isVPNOff { loadError = Self._vpnOffMessage }
			// Off Wi-Fi a VPN that's on can look off, so don't only blame the VPN.
			isVPNMissing = isVPNOff && !VPNConnector.isVPNOn()
			if isOffWiFi, !isVPNMissing, !needsPairing, !needsPairingAgain { loadError = Self._offWiFiMessage }
		}
	}

	/// Allows a second for a tunnel Quill has only just started answering.
	private static func _isTunnelDown() async -> Bool {
		if LoopbackVPN.isEnabled { LoopbackVPN.shared.startIfEnabled() }
		var isUp = await Task.detached(operation: { VPNConnector.isTunnelUp() }).value
		if !isUp {
			try? await Task.sleep(nanoseconds: 1_000_000_000)
			isUp = await Task.detached(operation: { VPNConnector.isTunnelUp() }).value
		}
		return !isUp
	}

	private static var _offWiFiMessage: String {
		.localized("This may need Wi-Fi. Connect to Wi-Fi, keep your VPN on, and try again.")
	}

	private static var _vpnOffMessage: String {
		VPNConnector.isLocalDevVPNInstalled && !LoopbackVPN.isEnabled
			? .localized("Connect LocalDevVPN and this page loads.")
			: .localized("Turn on the Quill tunnel in WireGuard and this page loads.")
	}

	/// Removes the app and its data from the device.
	func uninstall(_ app: DeviceAppRules.App) async {
		guard app.bundleID != Bundle.main.bundleIdentifier else { return }
		await _work {
			#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
			try await Self.background { try JITTunnel().uninstall(app.bundleID) }
			#endif
		}
	}

	func removeUnusedProfiles() async {
		let uuids = unused.map(\.uuid)
		await _work {
			#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
			try await Self.background { try JITTunnel().removeProfiles(uuids) }
			#endif
		}
	}

	private func _work(_ work: () async throws -> Void) async {
		guard !isWorking else { return }
		isWorking = true
		defer { isWorking = false }
		do {
			try await _prepare()
			try await work()
		} catch {
			DevLog.shared.error(error, while: "Changing the device", category: "My iPhone")
			failure = error.localizedDescription
		}
		await load()
	}

	private func _prepare() async throws {
		guard JITAvailability.isSupported else { throw JITError.unsupported }
		guard FileManager.default.fileExists(atPath: HeartbeatManager.pairingFile()) else {
			throw JITError.device(.localized("Add a pairing file first. Quill uses it to talk to your device."))
		}
		try await VPNConnector.ensureConnected()
	}

	#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
	private func _loadIcons() async {
		let missing = apps.map(\.bundleID).filter { icons[$0] == nil }
		guard !missing.isEmpty else { return }
		// Icons are extra, so a failure here isn't shown.
		if let found = try? await Self.background({ try JITTunnel().icons(for: missing) }) {
			icons.merge(found) { _, new in new }
		}
	}
	#endif

	/// The idevice calls block, so they get their own thread instead of one from Swift's pool.
	private nonisolated static func background<T>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
		try await withCheckedThrowingContinuation { continuation in
			Thread.detachNewThread {
				continuation.resume(with: Result { try work() })
			}
		}
	}
}

#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
extension JITTunnel {
	func inventory() throws -> DeviceInventory {
		DeviceInventory(apps: try installedApps(), profiles: try provisioningProfiles())
	}

	private func installedApps() throws -> [DeviceAppRules.App] {
		var client: OpaquePointer?
		try Self.check("Couldn't list your apps") {
			installation_proxy_connect_rsd(adapter, handshake, &client)
		}
		defer { if let client { installation_proxy_client_free(client) } }

		var result: UnsafeMutableRawPointer?
		var count = 0
		try Self.check("Couldn't list your apps") {
			installation_proxy_get_apps(client, nil, nil, 0, &result, &count)
		}
		guard let result else { return [] }

		let plists = result.bindMemory(to: UnsafeMutableRawPointer?.self, capacity: count)
		defer {
			for index in 0..<count { if let plist = plists[index] { plist_free(plist) } }
			idevice_data_free(result.assumingMemoryBound(to: UInt8.self), UInt(count * MemoryLayout<UnsafeMutableRawPointer?>.stride))
		}

		return (0..<count).compactMap { index -> DeviceAppRules.App? in
			guard let plist = plists[index], let info = Self.dictionary(from: plist) else { return nil }
			return DeviceAppRules.app(from: info)
		}
	}

	private func provisioningProfiles() throws -> [DeviceAppRules.Profile] {
		var client: OpaquePointer?
		try Self.check("Couldn't read your provisioning profiles") {
			misagent_connect_rsd(adapter, handshake, &client)
		}
		defer { if let client { misagent_client_free(client) } }

		var profiles: UnsafeMutablePointer<UnsafeMutablePointer<UInt8>?>?
		var lengths: UnsafeMutablePointer<Int>?
		var count = 0
		try Self.check("Couldn't read your provisioning profiles") {
			misagent_copy_all(client, &profiles, &lengths, &count)
		}
		guard let profiles, let lengths else { return [] }
		defer { misagent_free_profiles(profiles, lengths, count) }

		return (0..<count).compactMap { index -> DeviceAppRules.Profile? in
			guard let bytes = profiles[index] else { return nil }
			return DeviceAppRules.profile(from: Data(bytes: bytes, count: lengths[index]))
		}
	}

	func uninstall(_ bundleID: String) throws {
		var client: OpaquePointer?
		try Self.check("Couldn't delete the app") {
			installation_proxy_connect_rsd(adapter, handshake, &client)
		}
		defer { if let client { installation_proxy_client_free(client) } }
		try Self.check("Couldn't delete the app") {
			installation_proxy_uninstall(client, bundleID, nil)
		}
	}

	/// Tries every profile, then reports the first one that wouldn't go.
	func removeProfiles(_ uuids: [String]) throws {
		var client: OpaquePointer?
		try Self.check("Couldn't remove the profiles") {
			misagent_connect_rsd(adapter, handshake, &client)
		}
		defer { if let client { misagent_client_free(client) } }

		var failure: Error?
		for uuid in uuids {
			do {
				try Self.check("Couldn't remove a profile") { misagent_remove(client, uuid) }
			} catch {
				failure = failure ?? error
			}
		}
		if let failure { throw failure }
	}

	func icons(for bundleIDs: [String]) throws -> [String: Data] {
		var client: OpaquePointer?
		try Self.check("Couldn't read app icons") {
			springboard_services_connect_rsd(adapter, handshake, &client)
		}
		defer { if let client { springboard_services_free(client) } }

		var icons: [String: Data] = [:]
		for bundleID in bundleIDs {
			var result: UnsafeMutableRawPointer?
			var length = 0
			if let error = springboard_services_get_icon(client, bundleID, &result, &length) {
				idevice_error_free(error)
				continue
			}
			guard let result else { continue }
			icons[bundleID] = Data(bytes: result, count: length)
			idevice_data_free(result.assumingMemoryBound(to: UInt8.self), UInt(length))
		}
		return icons
	}
}
#endif
