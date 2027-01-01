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

	func testPCAPUsesEthernetAndFixesIPv6Frames() {
		// The link type is the last field of the header.
		XCTAssertEqual(Array(DeveloperToolsRules.pcapGlobalHeader()[20..<24]), [1, 0, 0, 0])

		let added = Data([0xBE, 0xEF, 0xBE, 0xEF, 0xBE, 0xEF, 0xBE, 0xEF, 0xBE, 0xEF, 0xBE, 0xEF, 0x08, 0x00])
		let v4 = added + Data([0x45, 0x01])
		XCTAssertEqual(DeveloperToolsRules.fixedEthernetFrame(v4), v4)
		let v6 = DeveloperToolsRules.fixedEthernetFrame(added + Data([0x60, 0x01]))
		XCTAssertEqual(Array(v6.suffix(4)), [0x86, 0xDD, 0x60, 0x01])
		XCTAssertEqual(v6.count, 16)
		// A real Ethernet frame is left alone.
		let real = Data(repeating: 0x11, count: 14) + Data([0x60])
		XCTAssertEqual(DeveloperToolsRules.fixedEthernetFrame(real), real)
	}

	func testCoordinates() {
		let tokyo = DeveloperToolsRules.Coordinate(latitude: 35.6762, longitude: 139.6503)
		XCTAssertEqual(DeveloperToolsRules.coordinate(latitude: " 35.6762", longitude: "139.6503 "), tokyo)
		XCTAssertEqual(DeveloperToolsRules.coordinate(latitude: "35,6762", longitude: "139,6503"), tokyo)
		XCTAssertEqual(DeveloperToolsRules.coordinate(latitude: "35.6762, 139.6503", longitude: "-122"), tokyo)
		XCTAssertNil(DeveloperToolsRules.coordinate(latitude: "91", longitude: "0"))
		XCTAssertNil(DeveloperToolsRules.coordinate(latitude: "0", longitude: "181"))
		XCTAssertNil(DeveloperToolsRules.coordinate(latitude: "nan", longitude: "0"))
		XCTAssertNil(DeveloperToolsRules.coordinate(latitude: "", longitude: "0"))
	}

	func testConditionTitles() {
		XCTAssertEqual(DeveloperToolsRules.conditionTitle("SlowNetworkCondition"), "Slow Network")
		XCTAssertEqual(DeveloperToolsRules.conditionTitle("ThermalCondition"), "Thermal")
		XCTAssertEqual(DeveloperToolsRules.conditionTitle("SlowNetwork100PctLoss"), "Slow Network 100 Pct Loss")
		XCTAssertEqual(DeveloperToolsRules.conditionTitle("GPUPerformanceState"), "GPU Performance State")
		XCTAssertEqual(DeveloperToolsRules.conditionTitle("Condition"), "Condition")
	}

	func testBattery() {
		let registry: [String: Any] = ["DesignCapacity": 4000, "NominalChargeCapacity": 3600, "CycleCount": 210, "Temperature": 3050]
		XCTAssertEqual(DeveloperToolsRules.battery(from: registry), .init(health: 90, cycles: 210, temperature: 30.5))
		// The gas gauge nests its values one level down.
		let gauge: [String: Any] = ["GasGauge": ["DesignCapacity": 100, "FullChargeCapacity": 104, "CycleCount": 1]]
		XCTAssertEqual(DeveloperToolsRules.battery(from: gauge), .init(health: 100, cycles: 1, temperature: nil))
		XCTAssertEqual(DeveloperToolsRules.battery(from: [:]), .init())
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
