import Foundation

/// The parts of pairing on the device itself that don't need a device: what's announced to
/// Settings, and who may answer. The work is in `OnDevicePairing`.
enum PairingRules {
	/// iOS 27's Settings lists hosts that announce this. Also in Info.plist, which iOS requires.
	static let serviceType = "_remotepairing-pairable-host._tcp."

	/// Whether any of these interfaces is a network Settings can find Quill on: Wi-Fi, a wired
	/// adapter ("en…"), or this device's own Personal Hotspot while something is joined to it
	/// ("bridge…"). Cellular and VPN interfaces don't carry the announcement.
	static func hasLocalNetwork(_ interfaces: [(name: String, address: String)]) -> Bool {
		interfaces.contains { interface in
			(interface.name.hasPrefix("en") || interface.name.hasPrefix("bridge"))
				&& !interface.address.lowercased().hasPrefix("fe80:")
				&& !interface.address.hasPrefix("169.254.")
		}
	}

	/// The announcement's TXT record, from the XML plist the idevice library hands over.
	static func txtRecord(from plist: Data) -> [String: Data]? {
		guard let values = (try? PropertyListSerialization.propertyList(from: plist, format: nil)) as? [String: Any] else { return nil }
		var record: [String: Data] = [:]
		for (key, value) in values {
			switch value {
			case let data as Data: record[key] = data
			case let text as String: record[key] = Data(text.utf8)
			default: return nil
			}
		}
		return record.isEmpty ? nil : record
	}

	/// Whether a connection comes from this device and not another one on the same Wi-Fi,
	/// which would leave Quill with a pairing file for the wrong device.
	static func isOwnAddress(_ peer: String, own: [String]) -> Bool {
		let peer = _plain(peer)
		return peer == "127.0.0.1" || peer == "::1" || own.contains { _plain($0) == peer }
	}

	/// Whether a failed connection means the device turned down the pairing itself, not that it
	/// couldn't be reached. Matches the idevice library's messages, as text or as Rust names.
	static func isRefusal(_ message: String) -> Bool {
		let text = message.lowercased().filter { $0 != " " }
		return ["pairverifyfailed", "pairingrejected", "srpauthfailed"].contains { text.contains($0) }
	}

	/// A refusal counts only for the file it was about, told apart by its date.
	static func isRefused(file: Date?, refused: Date?) -> Bool {
		guard let file, let refused else { return false }
		return abs(file.timeIntervalSince(refused)) < 0.001
	}

	/// "123456" as "123 456", the way Settings shows it.
	static func spaced(_ code: String) -> String {
		guard code.count == 6 else { return code }
		return "\(code.prefix(3)) \(code.suffix(3))"
	}

	/// Drops the interface ("%en0") and the IPv6 wrapping of an IPv4 address.
	private static func _plain(_ address: String) -> String {
		var plain = address.lowercased()
		if let percent = plain.firstIndex(of: "%") { plain = String(plain[..<percent]) }
		if plain.hasPrefix("::ffff:"), plain.contains(".") { plain.removeFirst("::ffff:".count) }
		return plain
	}
}
