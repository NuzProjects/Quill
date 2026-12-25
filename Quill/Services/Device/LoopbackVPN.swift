import Foundation

/// Answers the WireGuard app on 127.0.0.1 while Quill runs. See `WireGuardLoopback`.
final class LoopbackVPN {
	static let shared = LoopbackVPN()
	static let enabledKey = "Quill.wireGuardLoopback"

	static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

	private let lock = NSLock()
	private let loopback = WireGuardLoopback()
	private var descriptor: Int32 = -1

	/// Safe to call often. It also brings the socket back if iOS took it while Quill was suspended.
	/// Returns false if the port is taken, usually by another app doing the same job.
	@discardableResult
	func startIfEnabled() -> Bool {
		guard Self.isEnabled else { return true }
		lock.lock()
		defer { lock.unlock() }
		guard descriptor < 0 else { return true }

		let fd = socket(AF_INET, SOCK_DGRAM, 0)
		guard fd >= 0 else { return false }

		var address = sockaddr_in()
		address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
		address.sin_family = sa_family_t(AF_INET)
		address.sin_port = WireGuardLoopback.port.bigEndian
		address.sin_addr.s_addr = inet_addr("127.0.0.1")
		let bound = withUnsafePointer(to: &address) {
			$0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
				bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
			}
		}
		guard bound == 0 else {
			DevLog.shared.log(.error, "Couldn't listen for WireGuard: \(String(cString: strerror(errno)))", category: "Install")
			close(fd)
			return false
		}

		// An install pushes the whole app through here, so give bursts somewhere to wait.
		var size: Int32 = 1 << 20
		setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &size, socklen_t(MemoryLayout<Int32>.size))
		setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &size, socklen_t(MemoryLayout<Int32>.size))

		descriptor = fd
		let thread = Thread { [weak self] in self?._serve(fd) }
		thread.name = "Quill.WireGuardLoopback"
		thread.qualityOfService = .userInitiated
		thread.start()
		return true
	}

	func stop() {
		lock.lock()
		defer { lock.unlock() }
		guard descriptor >= 0 else { return }
		// The thread closes it, so the number can't be reused while it's still reading.
		shutdown(descriptor, SHUT_RDWR)
		descriptor = -1
	}

	private func _serve(_ fd: Int32) {
		var buffer = [UInt8](repeating: 0, count: 65_535)
		// Wake once a second, in case shutdown doesn't interrupt a UDP read.
		var timeout = timeval(tv_sec: 1, tv_usec: 0)
		setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

		while _isCurrent(fd) {
			var sender = sockaddr_storage()
			var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
			let count = withUnsafeMutablePointer(to: &sender) {
				$0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
					recvfrom(fd, &buffer, buffer.count, 0, $0, &length)
				}
			}
			if count < 0 {
				if errno == EAGAIN || errno == EINTR { continue }
				break
			}
			// A replaced thread may still be finishing while the new one starts.
			lock.lock()
			let reply = loopback.reply(to: Data(buffer[0..<count]))
			lock.unlock()
			guard let reply else { continue }
			reply.withUnsafeBytes { bytes in
				_ = withUnsafePointer(to: &sender) {
					$0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
						sendto(fd, bytes.baseAddress, bytes.count, 0, $0, length)
					}
				}
			}
		}

		lock.lock()
		if descriptor == fd { descriptor = -1 }
		close(fd)
		lock.unlock()
	}

	private func _isCurrent(_ fd: Int32) -> Bool {
		lock.lock()
		defer { lock.unlock() }
		return descriptor == fd
	}
}
