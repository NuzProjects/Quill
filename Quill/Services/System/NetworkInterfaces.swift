import Foundation

/// The device's own network addresses.
enum NetworkInterfaces {
	struct Address {
		let interface: String
		let address: String
		let isIPv4: Bool
		let isUp: Bool
	}

	/// Every IPv4 and IPv6 address, in the system's order.
	static func addresses() -> [Address] {
		var first: UnsafeMutablePointer<ifaddrs>?
		guard getifaddrs(&first) == 0, let first else { return [] }
		defer { freeifaddrs(first) }
		return sequence(first: first, next: { $0.pointee.ifa_next }).compactMap { entry in
			// Some interfaces have no address at all.
			guard let address = entry.pointee.ifa_addr else { return nil }
			let family = Int32(address.pointee.sa_family)
			guard [AF_INET, AF_INET6].contains(family), let text = text(address, socklen_t(address.pointee.sa_len)) else { return nil }
			return Address(
				interface: String(cString: entry.pointee.ifa_name),
				address: text,
				isIPv4: family == AF_INET,
				isUp: entry.pointee.ifa_flags & UInt32(IFF_UP) != 0
			)
		}
	}

	/// A socket address in its usual written form.
	static func text(_ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> String? {
		var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
		guard getnameinfo(address, length, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
		return String(cString: host)
	}
}
