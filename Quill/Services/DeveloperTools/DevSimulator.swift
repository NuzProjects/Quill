#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import Foundation
import IDevice

/// Location and condition simulation. iOS ends both as soon as the connection that started them
/// closes, so this keeps that connection open, and Quill running, until you stop them.
@MainActor
final class DevSimulator: ObservableObject {
	static let shared = DevSimulator()

	struct Condition: Equatable {
		let group: String
		let profile: String
	}

	@Published private(set) var coordinate: DeveloperToolsRules.Coordinate?
	@Published private(set) var condition: Condition?
	/// Why a simulation ended without being asked to.
	@Published private(set) var locationNotice: String?
	@Published private(set) var conditionNotice: String?

	private var _locationSession: LocationSession?
	private var _conditionSession: ConditionSession?
	private var _monitor: Task<Void, Never>?

	private init() {}

	// MARK: Location

	func setLocation(_ new: DeveloperToolsRules.Coordinate) async throws {
		locationNotice = nil
		if let session = _locationSession {
			if (try? await DevTunnelRunner.run(timeout: 10) { try session.set(new) }) != nil {
				if _locationSession === session { coordinate = new }
				return
			}
			_endLocation(session)
		}
		let session = try await DevTunnelRunner.perform(needsDiskImage: true) { tunnel in
			let session = try LocationSession(tunnel: tunnel)
			try session.set(new)
			return session
		}
		_locationSession = session
		coordinate = new
		_update()
	}

	func clearLocation() async {
		guard let session = _locationSession else { return }
		// Closing the connection ends it even if this fails.
		_ = try? await DevTunnelRunner.run(timeout: 10) { try session.clear() }
		_endLocation(session)
	}

	private func _endLocation(_ session: LocationSession, notice: String? = nil) {
		session.close()
		guard _locationSession === session else { return }
		_locationSession = nil
		coordinate = nil
		locationNotice = notice
		_update()
	}

	// MARK: Conditions

	func setCondition(_ new: Condition) async throws {
		conditionNotice = nil
		// Only one can be on at a time.
		await clearCondition()
		let session = try await DevTunnelRunner.perform(needsDiskImage: true) { tunnel in
			let session = try ConditionSession(tunnel: tunnel)
			try session.enable(new)
			return session
		}
		_conditionSession = session
		condition = new
		_update()
	}

	func clearCondition() async {
		guard let session = _conditionSession else { return }
		_ = try? await DevTunnelRunner.run(timeout: 10) { try session.disable() }
		_endCondition(session)
	}

	private func _endCondition(_ session: ConditionSession, notice: String? = nil) {
		session.close()
		guard _conditionSession === session else { return }
		_conditionSession = nil
		condition = nil
		conditionNotice = notice
		_update()
	}

	// MARK: Keeping it going

	private func _update() {
		let isActive = _locationSession != nil || _conditionSession != nil
		if isActive {
			BackgroundAudioManager.shared.start(for: .simulation)
		} else {
			BackgroundAudioManager.shared.stop(for: .simulation)
		}
		if !isActive {
			_monitor?.cancel()
			_monitor = nil
		} else if _monitor == nil {
			_monitor = Task { [weak self] in
				while !Task.isCancelled {
					try? await Task.sleep(nanoseconds: 10_000_000_000)
					guard !Task.isCancelled else { return }
					await self?._check()
				}
			}
		}
	}

	/// Keeps the connections from going idle, and notices when one is gone so the screen doesn't
	/// say something is on when it isn't.
	private func _check() async {
		let notice = String.localized("Stopped because the connection to your device was lost.")
		if let session = _locationSession {
			let works = (try? await DevTunnelRunner.run(timeout: 20) { try session.refresh() }) != nil
			if !works { _endLocation(session, notice: notice) }
		}
		if let session = _conditionSession {
			let works = (try? await DevTunnelRunner.run(timeout: 20) { try session.ping() }) != nil
			if !works { _endCondition(session, notice: notice) }
		}
	}
}

/// An Instruments connection that stays open. One call at a time: the handles aren't thread-safe.
private class InstrumentsSession: @unchecked Sendable {
	private let lock = NSLock()
	private let free: (OpaquePointer) -> Void
	private var tunnel: JITTunnel?
	private var server: OpaquePointer?
	private var client: OpaquePointer?

	init(
		tunnel: JITTunnel,
		start: (OpaquePointer, inout OpaquePointer?) throws -> Void,
		free: @escaping (OpaquePointer) -> Void
	) throws {
		self.free = free
		self.tunnel = tunnel
		let server = try tunnel.remoteServer()
		self.server = server
		try start(server, &client)
	}

	deinit { _close() }

	func call<T>(_ body: (OpaquePointer) throws -> T) throws -> T {
		lock.lock()
		defer { lock.unlock() }
		guard let client else { throw JITError.device("The connection is closed.") }
		return try body(client)
	}

	/// Closing can block, and may have to wait for a call that's stuck, so it gets its own thread.
	func close() {
		Thread.detachNewThread { [self] in
			lock.lock()
			defer { lock.unlock() }
			_close()
		}
	}

	private func _close() {
		if let client { free(client) }
		client = nil
		if let server { remote_server_free(server) }
		server = nil
		tunnel = nil
	}
}

private final class LocationSession: InstrumentsSession, @unchecked Sendable {
	private var current: DeveloperToolsRules.Coordinate?

	init(tunnel: JITTunnel) throws {
		try super.init(
			tunnel: tunnel,
			start: { server, client in
				try JITTunnel.check("Couldn't simulate the location") { location_simulation_new(server, &client) }
			},
			free: { location_simulation_free($0) }
		)
	}

	func set(_ new: DeveloperToolsRules.Coordinate) throws {
		try call { client in
			current = new
			try _send(new, to: client)
		}
	}

	/// Sends the location again, unless it was changed or cleared while this waited for its turn.
	func refresh() throws {
		try call { client in
			if let current { try _send(current, to: client) }
		}
	}

	private func _send(_ location: DeveloperToolsRules.Coordinate, to client: OpaquePointer) throws {
		try JITTunnel.check("Couldn't simulate the location") {
			location_simulation_set(client, location.latitude, location.longitude)
		}
	}

	func clear() throws {
		try call { client in
			current = nil
			try JITTunnel.check("Couldn't stop simulating the location") { location_simulation_clear(client) }
		}
	}
}

private final class ConditionSession: InstrumentsSession, @unchecked Sendable {
	init(tunnel: JITTunnel) throws {
		try super.init(
			tunnel: tunnel,
			start: { server, client in
				try JITTunnel.check("Couldn't change the condition") { condition_inducer_new(server, &client) }
			},
			free: { condition_inducer_free($0) }
		)
	}

	func enable(_ condition: DevSimulator.Condition) throws {
		try call { client in
			try JITTunnel.check("Couldn't turn the condition on") {
				condition_inducer_enable(client, condition.group, condition.profile)
			}
		}
	}

	func disable() throws {
		try call { client in
			try JITTunnel.check("Couldn't turn the condition off") { condition_inducer_disable(client) }
		}
		// iOS doesn't confirm turning it off. Asking something else makes sure it got the message.
		try ping()
	}

	func ping() throws {
		try call { client in
			var groups: UnsafeMutablePointer<UnsafeMutablePointer<IdeviceConditionGroup>?>?
			var count: UInt = 0
			try JITTunnel.check("The device didn't answer") {
				condition_inducer_available_conditions(client, &groups, &count)
			}
			if let groups { condition_inducer_groups_free(groups, count) }
		}
	}
}

#endif
