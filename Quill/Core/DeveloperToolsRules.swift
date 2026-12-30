import Foundation

/// Pure logic for Developer Tools: launch args/env parsing, DTX framing,
/// log filtering, PCAP serialization, plist value coercion, and Mach-O inspection.
enum DeveloperToolsRules {
	// MARK: - Launch Arguments & Environment

	/// Splits a shell-style argument string into tokens, respecting single/double quotes and backslash escapes.
	static func parseArguments(_ raw: String) -> [String] {
		var result: [String] = []
		var current = ""
		var inSingle = false
		var inDouble = false
		var escaping = false
		var hasToken = false

		for char in raw {
			if escaping {
				current.append(char)
				escaping = false
				hasToken = true
				continue
			}
			if char == "\\" && !inSingle {
				escaping = true
				hasToken = true
				continue
			}
			if char == "'" && !inDouble {
				inSingle.toggle()
				hasToken = true
				continue
			}
			if char == "\"" && !inSingle {
				inDouble.toggle()
				hasToken = true
				continue
			}
			if char.isWhitespace && !inSingle && !inDouble {
				if hasToken {
					result.append(current)
					current = ""
					hasToken = false
				}
				continue
			}
			current.append(char)
			hasToken = true
		}
		if hasToken {
			result.append(current)
		}
		return result
	}

	/// Parses `KEY=VALUE` lines (ignoring blank lines and `#` comments) into `["KEY=VALUE", ...]` strings.
	static func parseEnvironment(_ raw: String) -> [String] {
		raw.split(whereSeparator: \.isNewline).compactMap { line in
			let trimmed = line.trimmingCharacters(in: .whitespaces)
			guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return nil }
			guard let eq = trimmed.firstIndex(of: "="), eq != trimmed.startIndex else { return nil }
			let key = trimmed[..<eq].trimmingCharacters(in: .whitespaces)
			guard !key.isEmpty else { return nil }
			let value = trimmed[trimmed.index(after: eq)...]
			return "\(key)=\(value)"
		}
	}

	// MARK: - Plugin / Extension Rules

	/// Whether a bundle path should have its `CFBundleIdentifier` rewritten when re-identifying the parent app.
	static func isRewritablePluginBundle(_ path: String) -> Bool {
		path.hasSuffix(".app") || path.hasSuffix(".appex") || path.hasSuffix(".xctest")
	}

	/// Whether a relative path is a debug symbol artifact inside an app bundle (such as `PlugIns/Foo.dSYM`).
	static func isDebugSymbolBundle(_ path: String) -> Bool {
		let lower = path.lowercased()
		return lower.hasSuffix(".dsym") || lower.hasSuffix(".bcsymbolmap")
	}

	// MARK: - Custom Plist Value Coercion

	/// Parses a user-entered string into a property-list value (Bool, Int, Double, JSON array/dict, or String).
	static func parsePlistValue(_ raw: String) -> Any {
		let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
		switch trimmed.lowercased() {
		case "true", "yes": return true
		case "false", "no": return false
		default: break
		}
		if let intValue = Int(trimmed) { return intValue }
		if trimmed.contains("."), let doubleValue = Double(trimmed) { return doubleValue }
		if (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")) || (trimmed.hasPrefix("{") && trimmed.hasSuffix("}")),
		   let data = trimmed.data(using: .utf8),
		   let json = try? JSONSerialization.jsonObject(with: data) {
			return json
		}
		return raw
	}

	/// Formats any plist value back into an editable string representation.
	static func formatPlistValue(_ value: Any) -> String {
		if let bool = value as? Bool { return bool ? "true" : "false" }
		if let number = value as? NSNumber {
			return number.stringValue
		}
		if let string = value as? String { return string }
		if JSONSerialization.isValidJSONObject(value),
		   let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
		   let text = String(data: data, encoding: .utf8) {
			return text
		}
		return String(describing: value)
	}

	// MARK: - Live Log Filtering

	struct LogEntry: Identifiable, Equatable, Sendable {
		let id: Int
		let timestamp: Date
		let pid: UInt32
		let level: String
		let process: String
		let subsystem: String?
		let message: String
	}

	static func levelName(_ raw: UInt8) -> String {
		switch raw {
		case 0x00: "Notice"
		case 0x01: "Info"
		case 0x02: "Debug"
		case 0x10: "Error"
		case 0x11: "Fault"
		default: "Log"
		}
	}

	static func matches(_ entry: LogEntry, query: String, pidFilter: UInt32?, minimumLevel: String? = nil) -> Bool {
		if let pidFilter, entry.pid != pidFilter { return false }
		if let minimumLevel, !minimumLevel.isEmpty, minimumLevel != "All" {
			let rank: (String) -> Int = { level in
				switch level {
				case "Debug": 0
				case "Info": 1
				case "Notice": 2
				case "Error": 3
				case "Fault": 4
				default: 1
				}
			}
			if rank(entry.level) < rank(minimumLevel) { return false }
		}
		let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.isEmpty else { return true }
		let q = trimmed.lowercased()
		return entry.message.lowercased().contains(q)
			|| entry.process.lowercased().contains(q)
			|| (entry.subsystem?.lowercased().contains(q) ?? false)
	}

	// MARK: - PCAP Serialization

	/// Standard libpcap global header (little-endian, microsecond resolution, DLT_RAW link type = 101).
	static func pcapGlobalHeader(linkType: UInt32 = 101, snapLen: UInt32 = 65535) -> Data {
		var data = Data()
		data.appendLE(UInt32(0xA1B2C3D4))
		data.appendLE(UInt16(2))
		data.appendLE(UInt16(4))
		data.appendLE(Int32(0))
		data.appendLE(UInt32(0))
		data.appendLE(snapLen)
		data.appendLE(linkType)
		return data
	}

	/// Standard libpcap record header + payload bytes.
	static func pcapPacketRecord(seconds: UInt32, microseconds: UInt32, payload: Data) -> Data {
		var data = Data(capacity: 16 + payload.count)
		data.appendLE(seconds)
		data.appendLE(microseconds)
		data.appendLE(UInt32(payload.count))
		data.appendLE(UInt32(payload.count))
		data.append(payload)
		return data
	}

	// MARK: - DTX Framing (testmanagerd)

	/// Minimal DTX message header (`0x1F3D5B79`, 32 bytes) used by `testmanagerd` over RemotePairing RSD.
	struct DTXHeader: Equatable, Sendable {
		static let magic: UInt32 = 0x1F3D5B79
		static let size: Int = 32

		let fragmentId: UInt16
		let fragmentCount: UInt16
		let length: UInt32
		let identifier: UInt32
		let conversationIndex: UInt32
		let channelCode: UInt32
		let expectsReply: UInt32

		func encode() -> Data {
			var data = Data(capacity: Self.size)
			data.appendLE(Self.magic)
			data.appendLE(UInt32(Self.size))
			data.appendLE(fragmentId)
			data.appendLE(fragmentCount)
			data.appendLE(length)
			data.appendLE(identifier)
			data.appendLE(conversationIndex)
			data.appendLE(channelCode)
			data.appendLE(expectsReply)
			return data
		}

		static func decode(_ data: Data) -> DTXHeader? {
			guard data.count >= size else { return nil }
			let magic = data.readLE32(at: 0)
			guard magic == Self.magic else { return nil }
			return DTXHeader(
				fragmentId: data.readLE16(at: 8),
				fragmentCount: data.readLE16(at: 10),
				length: data.readLE32(at: 12),
				identifier: data.readLE32(at: 16),
				conversationIndex: data.readLE32(at: 20),
				channelCode: data.readLE32(at: 24),
				expectsReply: data.readLE32(at: 28)
			)
		}
	}

	/// Wraps a payload in a single-fragment DTX frame (`messageType` + `auxiliaryLength` + `totalLength` + payload).
	static func dtxFrame(
		identifier: UInt32,
		channelCode: UInt32 = 0,
		conversationIndex: UInt32 = 0,
		expectsReply: Bool = true,
		messageType: UInt32 = 2,
		auxiliary: Data = Data(),
		objectPayload: Data = Data()
	) -> Data {
		let payloadHeaderSize = 16
		let bodyLength = UInt32(payloadHeaderSize + auxiliary.count + objectPayload.count)
		let totalPayloadLength = UInt64(auxiliary.count + objectPayload.count)
		let header = DTXHeader(
			fragmentId: 0,
			fragmentCount: 1,
			length: bodyLength,
			identifier: identifier,
			conversationIndex: conversationIndex,
			channelCode: channelCode,
			expectsReply: expectsReply ? 1 : 0
		)
		var out = header.encode()
		out.appendLE(messageType)
		out.appendLE(UInt32(auxiliary.count))
		out.appendLE(totalPayloadLength)
		out.append(auxiliary)
		out.append(objectPayload)
		return out
	}

	// MARK: - Mach-O Inspector

	struct MachOInfo: Equatable, Sendable {
		var architectures: [String]
		var isEncrypted: Bool
		var minimumOS: String?
		var sdkVersion: String?
		var linkedLibraries: [String]
		var rpaths: [String]
		var hasCodeSignature: Bool
	}

	/// Parses Mach-O headers (thin or fat) to inspect architectures, min OS/SDK, linked dylibs, rpaths, and encryption.
	static func inspectMachO(_ data: Data) -> MachOInfo? {
		guard data.count >= 8 else { return nil }
		let beMagic = data.readBE32(at: 0)
		var sliceOffsets: [Int] = [0]
		if beMagic == 0xCAFEBABE || beMagic == 0xCAFEBABF {
			let is64 = beMagic == 0xCAFEBABF
			let count = Int(data.readBE32(at: 4))
			let entrySize = is64 ? 32 : 20
			guard count > 0, count < 32, data.count >= 8 + count * entrySize else { return nil }
			sliceOffsets = (0..<count).map { index in
				let base = 8 + index * entrySize
				return is64 ? Int(data.readBE64(at: base + 8)) : Int(data.readBE32(at: base + 8))
			}
		}

		var archs: [String] = []
		var isEncrypted = false
		var minOS: String?
		var sdk: String?
		var dylibs: [String] = []
		var rpaths: [String] = []
		var hasCodeSig = false

		for offset in sliceOffsets {
			guard offset >= 0, offset + 28 <= data.count else { continue }
			let magic = data.readLE32(at: offset)
			let is64: Bool
			switch magic {
			case 0xFEEDFACF: is64 = true
			case 0xFEEDFACE: is64 = false
			default: continue
			}
			let headerSize = is64 ? 32 : 28
			guard offset + headerSize <= data.count else { continue }

			let cpuType = data.readLE32(at: offset + 4)
			let cpuSubtype = data.readLE32(at: offset + 8) & 0x00FF_FFFF
			archs.append(architectureName(cpuType: cpuType, cpuSubtype: cpuSubtype))

			let ncmds = Int(data.readLE32(at: offset + 16))
			let sizeofcmds = Int(data.readLE32(at: offset + 20))
			guard sizeofcmds >= 0, offset + headerSize + sizeofcmds <= data.count else { continue }

			var cursor = offset + headerSize
			for _ in 0..<ncmds {
				guard cursor + 8 <= data.count else { break }
				let cmd = data.readLE32(at: cursor)
				let cmdsize = Int(data.readLE32(at: cursor + 4))
				guard cmdsize >= 8, cursor + cmdsize <= data.count else { break }

				switch cmd {
				case 0x21, 0x2C: // LC_ENCRYPTION_INFO / LC_ENCRYPTION_INFO_64
					if cmdsize >= 20, data.readLE32(at: cursor + 16) != 0 {
						isEncrypted = true
					}
				case 0x1D: // LC_CODE_SIGNATURE
					hasCodeSig = true
				case 0x25: // LC_VERSION_MIN_IPHONEOS
					if cmdsize >= 16, minOS == nil {
						minOS = formatPackedVersion(data.readLE32(at: cursor + 8))
						sdk = formatPackedVersion(data.readLE32(at: cursor + 12))
					}
				case 0x32: // LC_BUILD_VERSION
					if cmdsize >= 20, minOS == nil {
						minOS = formatPackedVersion(data.readLE32(at: cursor + 12))
						sdk = formatPackedVersion(data.readLE32(at: cursor + 16))
					}
				case 0x0C, 0x8000_0018, 0x8000_001F, 0x8000_0023: // LC_LOAD_DYLIB, WEAK, REEXPORT, UPWARD
					if cmdsize >= 24 {
						let nameOffset = Int(data.readLE32(at: cursor + 8))
						if let path = readCString(data, start: cursor + nameOffset, end: cursor + cmdsize), !dylibs.contains(path) {
							dylibs.append(path)
						}
					}
				case 0x8000_001C: // LC_RPATH
					if cmdsize >= 12 {
						let nameOffset = Int(data.readLE32(at: cursor + 8))
						if let path = readCString(data, start: cursor + nameOffset, end: cursor + cmdsize), !rpaths.contains(path) {
							rpaths.append(path)
						}
					}
				default:
					break
				}
				cursor += cmdsize
			}
		}

		guard !archs.isEmpty else { return nil }
		return MachOInfo(
			architectures: archs,
			isEncrypted: isEncrypted,
			minimumOS: minOS,
			sdkVersion: sdk,
			linkedLibraries: dylibs,
			rpaths: rpaths,
			hasCodeSignature: hasCodeSig
		)
	}

	private static func architectureName(cpuType: UInt32, cpuSubtype: UInt32) -> String {
		switch cpuType {
		case 0x0100_000C: // CPU_TYPE_ARM64
			return cpuSubtype == 2 ? "arm64e" : "arm64"
		case 0x0000_000C: // CPU_TYPE_ARM
			return "armv7"
		case 0x0100_0007: // CPU_TYPE_X86_64
			return "x86_64"
		default:
			return String(format: "0x%x", cpuType)
		}
	}

	private static func formatPackedVersion(_ value: UInt32) -> String {
		let major = value >> 16
		let minor = (value >> 8) & 0xFF
		let patch = value & 0xFF
		return patch == 0 ? "\(major).\(minor)" : "\(major).\(minor).\(patch)"
	}

	private static func readCString(_ data: Data, start: Int, end: Int) -> String? {
		guard start >= 0, start < end, end <= data.count else { return nil }
		let slice = data[data.index(data.startIndex, offsetBy: start)..<data.index(data.startIndex, offsetBy: end)]
		let trimmed = slice.prefix { $0 != 0 }
		return String(bytes: trimmed, encoding: .utf8)
	}

	// MARK: - Formatting

	static func formatEnergy(_ value: Double) -> String {
		String(format: "%.1f", value)
	}

	static func formatByteCount(_ bytes: Int64) -> String {
		ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
	}
}

private extension Data {
	mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
		var le = value.littleEndian
		Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
	}

	func readLE16(at offset: Int) -> UInt16 {
		let s = startIndex
		return UInt16(self[s + offset]) | (UInt16(self[s + offset + 1]) << 8)
	}

	func readLE32(at offset: Int) -> UInt32 {
		let s = startIndex
		return UInt32(self[s + offset])
			| (UInt32(self[s + offset + 1]) << 8)
			| (UInt32(self[s + offset + 2]) << 16)
			| (UInt32(self[s + offset + 3]) << 24)
	}

	func readBE32(at offset: Int) -> UInt32 {
		let s = startIndex
		return (UInt32(self[s + offset]) << 24)
			| (UInt32(self[s + offset + 1]) << 16)
			| (UInt32(self[s + offset + 2]) << 8)
			| UInt32(self[s + offset + 3])
	}

	func readBE64(at offset: Int) -> UInt64 {
		(UInt64(readBE32(at: offset)) << 32) | UInt64(readBE32(at: offset + 4))
	}
}
