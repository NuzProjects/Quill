import XCTest
@testable import QuillCore

final class MachOPlatformTests: XCTestCase {
	private func little(_ values: [UInt32]) -> Data {
		Data(values.flatMap { value in (0..<4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) } })
	}

	/// A 64-bit file with a single LC_BUILD_VERSION.
	private func library(platform: UInt32) -> Data {
		little([0xFEEDFACF, 0x0100000C, 0, 6, 1, 24, 0, 0, 0x32, 24, platform, 0, 0, 0])
	}

	func testPlatforms() {
		XCTAssertTrue(MachOPlatform.supportsWatch(library(platform: 4)))
		XCTAssertFalse(MachOPlatform.supportsWatch(library(platform: 2)))
	}

	func testUniversalFile() {
		let thin = library(platform: 4)
		// Header and one entry, written big-endian.
		let header = little([0xCAFEBABE, 1, 0x0100000C, 0, 28, UInt32(thin.count), 0].map(\.byteSwapped))
		XCTAssertTrue(MachOPlatform.supportsWatch(header + thin))
	}

	func testJunk() {
		XCTAssertFalse(MachOPlatform.supportsWatch(Data()))
		XCTAssertFalse(MachOPlatform.supportsWatch(Data(repeating: 7, count: 64)))
	}
}
