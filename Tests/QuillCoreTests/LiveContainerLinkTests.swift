import XCTest
@testable import QuillCore

final class LiveContainerLinkTests: XCTestCase {
	func testFileNameNeedsNoEscaping() {
		XCTAssertEqual(LiveContainerLink.fileName(for: "My App: 2 / é"), "My-App-2.ipa")
		XCTAssertEqual(LiveContainerLink.fileName(for: "UTM_SE-4"), "UTM_SE-4.ipa")
		XCTAssertEqual(LiveContainerLink.fileName(for: "日本"), "App.ipa")
		XCTAssertEqual(LiveContainerLink.fileName(for: nil), "App.ipa")
	}

	func testInstallLinkCarriesTheDownloadAddress() throws {
		let ipa = try XCTUnwrap(URL(string: "http://127.0.0.1:5000/abc/My-App.ipa"))
		let link = try XCTUnwrap(LiveContainerLink.installURL(downloading: ipa))
		XCTAssertEqual(link.scheme, "livecontainer")
		XCTAssertEqual(link.host, "install")
		let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems
		XCTAssertEqual(items?.first { $0.name == "url" }?.value, ipa.absoluteString)
	}
}
