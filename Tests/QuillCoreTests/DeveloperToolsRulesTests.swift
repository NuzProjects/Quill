import XCTest
@testable import QuillCore

final class DeveloperToolsRulesTests: XCTestCase {
	func testParseArgumentsHandlesQuotesAndEscapes() {
		XCTAssertEqual(
			DeveloperToolsRules.parseArguments(#"-FIRDebugEnabled --name "Hello World" --tag 'a b' foo\ bar"#),
			["-FIRDebugEnabled", "--name", "Hello World", "--tag", "a b", "foo bar"]
		)
		XCTAssertEqual(DeveloperToolsRules.parseArguments("   "), [])
	}

	func testParseEnvironmentSkipsCommentsAndInvalidLines() {
		let raw = """
		# comment
		NSZombieEnabled=YES
		API_URL=https://example.com/a=b
		INVALID
		=nokey
		"""
		XCTAssertEqual(
			DeveloperToolsRules.parseEnvironment(raw),
			["NSZombieEnabled=YES", "API_URL=https://example.com/a=b"]
		)
	}

	func testPluginAndDebugSymbolPredicates() {
		XCTAssertTrue(DeveloperToolsRules.isRewritablePluginBundle("PlugIns/Widget.appex"))
		XCTAssertTrue(DeveloperToolsRules.isRewritablePluginBundle("PlugIns/Runner.xctest"))
		XCTAssertTrue(DeveloperToolsRules.isRewritablePluginBundle("Watch/App.app"))
		XCTAssertFalse(DeveloperToolsRules.isRewritablePluginBundle("Frameworks/Foo.framework"))

		XCTAssertTrue(DeveloperToolsRules.isDebugSymbolBundle("PlugIns/Widget.appex.dSYM"))
		XCTAssertTrue(DeveloperToolsRules.isDebugSymbolBundle("BCSymbolMaps/abc.bcsymbolmap"))
		XCTAssertFalse(DeveloperToolsRules.isDebugSymbolBundle("PlugIns/Widget.appex"))
	}

	func testParseAndFormatPlistValues() {
		XCTAssertEqual(DeveloperToolsRules.parsePlistValue("true") as? Bool, true)
		XCTAssertEqual(DeveloperToolsRules.parsePlistValue("NO") as? Bool, false)
		XCTAssertEqual(DeveloperToolsRules.parsePlistValue("42") as? Int, 42)
		XCTAssertEqual(DeveloperToolsRules.parsePlistValue("3.5") as? Double, 3.5)
		XCTAssertEqual(DeveloperToolsRules.parsePlistValue(#"["a","b"]"#) as? [String], ["a", "b"])
		XCTAssertEqual(DeveloperToolsRules.parsePlistValue("hello") as? String, "hello")
		XCTAssertEqual(DeveloperToolsRules.formatPlistValue(true), "true")
		XCTAssertEqual(DeveloperToolsRules.formatPlistValue(12), "12")
	}

	func testLogFiltering() {
		let entry = DeveloperToolsRules.LogEntry(
			id: 1,
			timestamp: Date(),
			pid: 42,
			level: "Error",
			process: "MyApp",
			subsystem: "com.example.net",
			message: "Request timed out"
		)
		XCTAssertTrue(DeveloperToolsRules.matches(entry, query: "timed out", pidFilter: 42, minimumLevel: "Notice"))
		XCTAssertFalse(DeveloperToolsRules.matches(entry, query: "", pidFilter: 99, minimumLevel: "All"))
		XCTAssertFalse(DeveloperToolsRules.matches(entry, query: "", pidFilter: nil, minimumLevel: "Fault"))
		XCTAssertTrue(DeveloperToolsRules.matches(entry, query: "com.example", pidFilter: nil, minimumLevel: nil))
	}

	func testPCAPHeaderAndRecord() {
		let header = DeveloperToolsRules.pcapGlobalHeader()
		XCTAssertEqual(header.count, 24)
		XCTAssertEqual(Array(header[0..<4]), [0xD4, 0xC3, 0xB2, 0xA1])

		let payload = Data([0x45, 0x00, 0x00, 0x14])
		let record = DeveloperToolsRules.pcapPacketRecord(seconds: 100, microseconds: 500, payload: payload)
		XCTAssertEqual(record.count, 20)
		XCTAssertEqual(Array(record[16..<20]), [0x45, 0x00, 0x00, 0x14])
	}

	func testDTXHeaderRoundTripAndFrame() {
		let frame = DeveloperToolsRules.dtxFrame(identifier: 7, channelCode: 2, expectsReply: true)
		let decoded = DeveloperToolsRules.DTXHeader.decode(frame)
		XCTAssertNotNil(decoded)
		XCTAssertEqual(decoded?.identifier, 7)
		XCTAssertEqual(decoded?.channelCode, 2)
		XCTAssertEqual(decoded?.expectsReply, 1)
		XCTAssertEqual(decoded?.length, 16)
		XCTAssertEqual(frame.count, 48)
		XCTAssertNil(DeveloperToolsRules.DTXHeader.decode(Data(repeating: 0, count: 32)))
	}

	func testInspectMachO64() {
		var binary = Data()
		func appendLE32(_ v: UInt32) {
			var le = v.littleEndian
			withUnsafeBytes(of: &le) { binary.append(contentsOf: $0) }
		}
		// LC_BUILD_VERSION (24 bytes): cmd=0x32, cmdsize=24, platform=2, minos=16.0.0, sdk=26.2.0, ntools=0
		var loadCmds = Data()
		func lc32(_ v: UInt32) {
			var le = v.littleEndian
			withUnsafeBytes(of: &le) { loadCmds.append(contentsOf: $0) }
		}
		lc32(0x32); lc32(24); lc32(2); lc32((16 << 16)); lc32((26 << 16) | (2 << 8)); lc32(0)

		// LC_LOAD_DYLIB (cmd=0x0C) with "/usr/lib/libc++.1.dylib"
		let dylibBytes = Array("/usr/lib/libc++.1.dylib\0".utf8)
		let pad = (4 - (dylibBytes.count % 4)) % 4
		let cmdSize = UInt32(24 + dylibBytes.count + pad)
		lc32(0x0C); lc32(cmdSize); lc32(24); lc32(0); lc32(0); lc32(0)
		loadCmds.append(contentsOf: dylibBytes)
		loadCmds.append(contentsOf: Array(repeating: UInt8(0), count: pad))

		// LC_CODE_SIGNATURE (cmd=0x1D, cmdsize=16)
		lc32(0x1D); lc32(16); lc32(0); lc32(0)

		// Mach-O 64 header (32 bytes)
		appendLE32(0xFEEDFACF)     // magic
		appendLE32(0x0100_000C)    // arm64
		appendLE32(0)              // subtype
		appendLE32(2)              // MH_EXECUTE
		appendLE32(3)              // ncmds
		appendLE32(UInt32(loadCmds.count))
		appendLE32(0)              // flags
		appendLE32(0)              // reserved
		binary.append(loadCmds)

		let info = DeveloperToolsRules.inspectMachO(binary)
		XCTAssertEqual(info?.architectures, ["arm64"])
		XCTAssertEqual(info?.minimumOS, "16.0")
		XCTAssertEqual(info?.sdkVersion, "26.2")
		XCTAssertEqual(info?.linkedLibraries, ["/usr/lib/libc++.1.dylib"])
		XCTAssertEqual(info?.hasCodeSignature, true)
		XCTAssertEqual(info?.isEncrypted, false)
	}
}
