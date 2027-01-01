import XCTest
@testable import QuillCore

final class ConsoleBufferTests: XCTestCase {
	private func entry(_ id: Int, pid: UInt32 = 1, _ message: String = "noise") -> DeveloperToolsRules.LogEntry {
		.init(id: id, timestamp: Date(timeIntervalSince1970: 0), pid: pid, level: "Notice", process: "app", subsystem: nil, message: message)
	}

	func testKeepsTheNewestLines() {
		let buffer = ConsoleBuffer(recentLimit: 10, visibleLimit: 3)
		for id in 1...100 { buffer.append(entry(id)) }
		XCTAssertEqual(buffer.snapshot(after: -1)?.entries.map(\.id), [98, 99, 100])
	}

	func testMatchesSurviveOtherLogs() {
		let buffer = ConsoleBuffer(recentLimit: 10, visibleLimit: 3)
		buffer.setFilter(.init(query: "wanted"))
		buffer.append(entry(1, "wanted"))
		for id in 2...500 { buffer.append(entry(id)) }
		XCTAssertEqual(buffer.snapshot(after: -1)?.entries.map(\.id), [1])
	}

	func testNewFilterLooksBack() {
		let buffer = ConsoleBuffer(recentLimit: 10, visibleLimit: 3)
		for id in 1...9 { buffer.append(entry(id, pid: UInt32(id % 2))) }
		buffer.setFilter(.init(pid: 0))
		XCTAssertEqual(buffer.snapshot(after: -1)?.entries.map(\.id), [4, 6, 8])
	}

	func testSnapshotOnlyWhenSomethingChanged() {
		let buffer = ConsoleBuffer()
		buffer.append(entry(1))
		let first = buffer.snapshot(after: -1)
		XCTAssertNotNil(first)
		XCTAssertNil(buffer.snapshot(after: first!.version))
		buffer.clear()
		XCTAssertEqual(buffer.snapshot(after: first!.version)?.entries.count, 0)
	}
}
