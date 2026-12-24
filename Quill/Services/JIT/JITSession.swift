#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import Foundation
import IDevice

/// The debug services on one tunnel. Follows StikDebug's StikJIT (MPL-2.0).
final class JITSession {
	private let tunnel: JITTunnel
	private var server: OpaquePointer?
	private var processControl: OpaquePointer?

	init() throws {
		tunnel = try JITTunnel()
		try JITTunnel.check("Couldn't connect to the developer services") {
			remote_server_connect_rsd(tunnel.adapter, tunnel.handshake, &server)
		}
		try JITTunnel.check("Couldn't connect to the developer services") {
			process_control_new(server, &processControl)
		}
	}

	deinit {
		if let processControl { process_control_free(processControl) }
		if let server { remote_server_free(server) }
	}

	/// Opens the app paused. An app that's already running is left as it is.
	func launchSuspended(_ bundleID: String) throws -> UInt64 {
		var pid: UInt64 = 0
		try JITTunnel.check("Couldn't open the app") {
			process_control_launch_app(processControl, bundleID, nil, 0, nil, 0, true, false, &pid)
		}
		// Not fatal: emulators just have less room before iOS closes them.
		if let error = process_control_disable_memory_limit(processControl, pid) {
			idevice_error_free(error)
		}
		return pid
	}

	/// Attaching a debugger is what allows JIT. Detaching lets the app carry on.
	func attach(pid: UInt64, usesScript: Bool) throws {
		var debugProxy: OpaquePointer?
		try JITTunnel.check("Couldn't connect to the debugger") {
			debug_proxy_connect_rsd(tunnel.adapter, tunnel.handshake, &debugProxy)
		}
		guard let debugProxy else { throw JITError.device("Couldn't connect to the debugger.") }
		defer { debug_proxy_free(debugProxy) }

		debug_proxy_send_ack(debugProxy)
		_ = try? send("QStartNoAckMode", to: debugProxy)
		debug_proxy_set_ack_mode(debugProxy, 0)

		if usesScript {
			try JITScriptRunner(pid: Int32(pid), debugProxy: debugProxy).run()
		} else {
			let reply = try send("vAttach;\(String(pid, radix: 16))", to: debugProxy)
			if reply.hasPrefix("E") { throw JITError.device("The debugger couldn't attach (\(reply)). The app has to be signed with an Apple ID or development certificate.") }
			_ = try send("D", to: debugProxy)
		}
	}

	static func kill(pid: UInt64) throws {
		let session = try JITSession()
		try JITTunnel.check("Couldn't close the app") {
			process_control_kill_app(session.processControl, pid)
		}
	}

	private func send(_ command: String, to debugProxy: OpaquePointer) throws -> String {
		guard let handle = debugserver_command_new(command, nil, 0) else {
			throw JITError.device("Couldn't build the debugger command.")
		}
		defer { debugserver_command_free(handle) }

		var response: UnsafeMutablePointer<CChar>?
		try JITTunnel.check("The debugger didn't respond") {
			debug_proxy_send_command(debugProxy, handle, &response)
		}
		guard let response else { return "" }
		defer { idevice_string_free(response) }
		return String(cString: response)
	}
}

#endif
