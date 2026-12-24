#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import Foundation
import IDevice
import JavaScriptCore

/// Runs the universal JIT script against an app over the debug proxy. On devices with TXM
/// (iOS 26 and later) the app asks the debugger to prepare each JIT memory region by
/// hitting a breakpoint, and the script answers until the app says it's done.
///
/// Adapted from StikDebug's StikJIT `ScriptRunner` (MPL-2.0).
final class JITScriptRunner {
	private static let pageSize: UInt64 = 16384
	private static let commandLength = 19
	private static let commandsPerBatch = 128

	private let pid: Int32
	private let debugProxy: OpaquePointer
	private var context: JSContext?
	private var failure: String?
	private var ended = false

	init(pid: Int32, debugProxy: OpaquePointer) {
		self.pid = pid
		self.debugProxy = debugProxy
	}

	func run() throws {
		guard
			let url = Bundle.main.url(forResource: "universal", withExtension: "js"),
			let source = try? String(contentsOf: url, encoding: .utf8),
			let context = JSContext()
		else { throw JITError.device("The JIT script is missing from this build of Quill.") }
		self.context = context

		context.exceptionHandler = { [weak self] _, value in
			// Ending the script on purpose arrives here too.
			guard let self, !self.ended else { return }
			self.failure = value?.toString() ?? "The JIT script failed."
		}

		let getPID: @convention(block) () -> Int = { [pid] in Int(pid) }
		let send: @convention(block) (String) -> String = { [weak self] in self?.send($0) ?? "" }
		let prepare: @convention(block) (Double, Double) -> String = { [weak self] address, length in
			self?.prepareRegion(UInt64(address), length: UInt64(length)) ?? ""
		}
		let log: @convention(block) (JSValue) -> Void = { value in
			DevLog.shared.log(.info, value.toString() ?? "", category: "JIT")
		}
		context.setObject(getPID, forKeyedSubscript: "get_pid" as NSString)
		context.setObject(send, forKeyedSubscript: "send_command" as NSString)
		context.setObject(prepare, forKeyedSubscript: "prepare_memory_region" as NSString)
		context.setObject(log, forKeyedSubscript: "log" as NSString)

		context.evaluateScript(source)
		if let failure { throw JITError.device(failure) }
	}

	/// Ends the script. Without this it would keep asking a dead app to continue.
	private func stop(_ reason: String?) {
		ended = true
		if let reason { failure = failure ?? reason }
		guard let current = JSContext.current() ?? context else { return }
		current.exception = JSValue(newErrorFromMessage: reason ?? "The app closed.", in: current)
	}

	private func send(_ command: String) -> String {
		guard let handle = debugserver_command_new(command, nil, 0) else { return "" }
		defer { debugserver_command_free(handle) }

		var response: UnsafeMutablePointer<CChar>?
		if let error = debug_proxy_send_command(debugProxy, handle, &response) {
			stop(JITTunnel.consume(error))
			return ""
		}
		guard let response else { return "" }
		defer { idevice_string_free(response) }
		let text = String(cString: response)
		// W and X are debugserver's "the process exited" replies.
		if command == "c", text.hasPrefix("W") || text.hasPrefix("X") {
			stop(nil)
		} else if command == "c", text.hasPrefix("E") {
			stop("The debugger couldn't attach (\(text)). The app has to be signed with an Apple ID or development certificate.")
		}
		return text
	}

	/// Writes one byte to every page of the region, which is what makes TXM allow it to run.
	private func prepareRegion(_ address: UInt64, length: UInt64) -> String {
		guard length > 0 else { return "OK" }
		let pages = Int((length - 1) / Self.pageSize + 1)
		var commands = [UInt8]()
		commands.reserveCapacity(pages * Self.commandLength)

		for page in 0..<pages {
			let hex = String(address + UInt64(page) * Self.pageSize, radix: 16)
			let body = "M" + String(repeating: "0", count: max(0, 9 - hex.count)) + hex + ",1:69"
			let checksum = body.utf8.reduce(UInt8(0), &+)
			commands.append(contentsOf: Array("$\(body)#\(String(format: "%02x", checksum))".utf8))
		}

		for start in stride(from: 0, to: pages, by: Self.commandsPerBatch) {
			let count = min(Self.commandsPerBatch, pages - start)
			let error = commands.withUnsafeBufferPointer { buffer in
				debug_proxy_send_raw(debugProxy, buffer.baseAddress! + start * Self.commandLength, UInt(count * Self.commandLength))
			}
			if let error {
				stop(JITTunnel.consume(error))
				return ""
			}
			for _ in 0..<count {
				var response: UnsafeMutablePointer<CChar>?
				let error = debug_proxy_read_response(debugProxy, &response)
				if let response { idevice_string_free(response) }
				if let error {
					stop(JITTunnel.consume(error))
					return ""
				}
			}
		}
		return "OK"
	}
}

#endif
