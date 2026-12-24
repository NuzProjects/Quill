import XCTest
@testable import QuillCore

final class TweakRulesTests: XCTestCase {
	private let base = URL(string: "https://repo.example.com/apt")!

	func testVersionOrder() {
		XCTAssertEqual(TweakRules.compare("1.10", "1.9"), .orderedDescending)
		XCTAssertEqual(TweakRules.compare("v2.0", "2.0"), .orderedSame)
		XCTAssertEqual(TweakRules.compare("1.0~beta1", "1.0"), .orderedAscending)
		XCTAssertEqual(TweakRules.compare("1.0-2", "1.0-1"), .orderedDescending)
		XCTAssertEqual(TweakRules.compare("1.0", "1.0.1"), .orderedAscending)
	}

	func testReadsPackagesKeepingTheNewestFreeOne() {
		let text = """
		Package: com.example.a
		Name: Alpha
		Version: 1.0
		Architecture: iphoneos-arm
		Filename: debs/a_1.0.deb

		Package: com.example.a
		Name: Alpha
		Version: 1.2
		Architecture: iphoneos-arm
		Depends: mobilesubstrate (>= 0.9), com.example.lib
		Description: Does things
		 and more things
		Filename: ./debs/a 1.2.deb

		Package: com.example.paid
		Version: 1.0
		Architecture: iphoneos-arm
		Tag: cydia::commercial
		Filename: debs/paid.deb

		Package: com.example.mac
		Version: 1.0
		Architecture: darwin-amd64
		Filename: debs/mac.deb

		Package: com.example.plain
		Version: 1.0
		Architecture: iphoneos-arm
		Filename: http://insecure.example.com/x.deb
		"""
		let packages = APTIndex.packages(text.replacingOccurrences(of: "\n", with: "\r\n"), base: base)
		XCTAssertEqual(packages.map(\.id), ["com.example.a"])
		XCTAssertEqual(packages[0].version, "1.2")
		XCTAssertEqual(packages[0].needs, ["com.example.lib"])
		XCTAssertEqual(packages[0].summary, "Does things")
		XCTAssertEqual(packages[0].url.absoluteString, "https://repo.example.com/apt/debs/a%201.2.deb")
	}

	func testRepositoryAddresses() {
		XCTAssertEqual(TweakRules.repositoryURL("repo.example.com")?.absoluteString, "https://repo.example.com")
		XCTAssertEqual(TweakRules.repositoryURL("http://repo.example.com/apt/Packages.bz2")?.absoluteString, "https://repo.example.com/apt")
		XCTAssertNil(TweakRules.repositoryURL("not a repo"))
		XCTAssertNil(TweakRules.repositoryURL("ftp://repo.example.com"))
	}

	func testFindsTheSavedTweakFromAnOldContainerPath() {
		let id = "3F2504E0-4F89-11D3-9A0C-0305E82C3301"
		XCTAssertEqual(TweakRules.libraryID(fromPath: "/var/mobile/Containers/Data/Application/OLD/Documents/Quill/Tweaks/\(id)/a.deb"), id)
		XCTAssertNil(TweakRules.libraryID(fromPath: "/tmp/QuillTweak_\(id)/a.deb"))
	}

	func testRememberedTweaks() {
		XCTAssertNil(TweakRules.remembered(previous: nil, chosen: [], inputWasSigned: false))
		XCTAssertEqual(TweakRules.remembered(previous: ["a"], chosen: [], inputWasSigned: false), [])
		XCTAssertEqual(TweakRules.remembered(previous: ["a"], chosen: ["b"], inputWasSigned: false), ["b"])
		XCTAssertEqual(TweakRules.remembered(previous: ["a"], chosen: [], inputWasSigned: true), ["a"])
		XCTAssertEqual(TweakRules.remembered(previous: ["a"], chosen: ["a", "b"], inputWasSigned: true), ["a", "b"])
	}

	func testSameGitHubTweakAcrossReleases() {
		XCTAssertEqual(GitHubTweaks.packageID("com.example.tweak_1.2.3_iphoneos-arm.deb"), GitHubTweaks.packageID("com.example.tweak_1.3.0_iphoneos-arm.deb"))
		XCTAssertEqual(GitHubTweaks.packageID("Tweak-v5.dylib"), "tweak.dylib")
		XCTAssertNotEqual(GitHubTweaks.packageID("Tweak.dylib"), GitHubTweaks.packageID("Tweak.deb"))
	}
}
