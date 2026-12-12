import Foundation

/// Works out how much of the app a download request asks for, from its Range header.
enum PayloadRange {
	/// The number of bytes a request will be sent, out of a file of `size` bytes.
	/// No header, or one we can't read (including several ranges), means the whole file.
	static func bytes(header: String?, size: Int64) -> Int64 {
		guard size > 0 else { return 0 }
		guard let header, header.lowercased().hasPrefix("bytes="), !header.contains(",") else { return size }
		let spec = header.dropFirst("bytes=".count)
		let parts = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
			.map { $0.trimmingCharacters(in: .whitespaces) }
		guard parts.count == 2 else { return size }
		switch (Int64(parts[0]), Int64(parts[1])) {
		case let (start?, end?):
			guard start <= end, start < size else { return 0 }
			return min(end, size - 1) - start + 1
		case let (start?, nil):
			guard start < size else { return 0 }
			return size - start
		case let (nil, tail?):
			return min(max(tail, 0), size)
		default:
			return size
		}
	}
}
