import Foundation

/// Reads which platform a Mach-O was built for, so an iPhone library isn't put into a watch app,
/// where it would stop the app from opening.
enum MachOPlatform {
	static func supportsWatch(_ data: Data) -> Bool {
		let bytes = [UInt8](data.prefix(8))
		guard bytes.count == 8 else { return false }
		// A universal file: big-endian header, then one entry per slice.
		if bytes[0] == 0xCA, bytes[1] == 0xFE, bytes[2] == 0xBA, bytes[3] == 0xBE {
			let count = Int(big(data, 4) ?? 0)
			return (0..<min(count, 16)).contains { index in
				guard let offset = big(data, 8 + index * 20 + 8) else { return false }
				return thinIsWatch(data, at: Int(offset))
			}
		}
		return thinIsWatch(data, at: 0)
	}

	private static func thinIsWatch(_ data: Data, at start: Int) -> Bool {
		guard let magic = little(data, start), magic == 0xFEEDFACE || magic == 0xFEEDFACF, let count = little(data, start + 16) else { return false }
		var offset = start + (magic == 0xFEEDFACF ? 32 : 28)
		for _ in 0..<min(Int(count), 1000) {
			guard let command = little(data, offset), let size = little(data, offset + 4), size >= 8 else { return false }
			// LC_VERSION_MIN_WATCHOS, or LC_BUILD_VERSION naming watchOS.
			if command == 0x30 { return true }
			if command == 0x32, little(data, offset + 8) == 4 { return true }
			offset += Int(size)
		}
		return false
	}

	private static func little(_ data: Data, _ offset: Int) -> UInt32? {
		guard offset >= 0, offset + 4 <= data.count else { return nil }
		let start = data.startIndex + offset
		return (0..<4).reduce(0) { $0 | UInt32(data[start + $1]) << ($1 * 8) }
	}

	private static func big(_ data: Data, _ offset: Int) -> UInt32? {
		little(data, offset).map(\.byteSwapped)
	}
}
