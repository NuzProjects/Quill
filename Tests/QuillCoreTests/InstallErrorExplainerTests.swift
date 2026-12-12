import XCTest
@testable import QuillCore

final class InstallErrorExplainerTests: XCTestCase {
	private struct ToolError: Error {
		let _message: String
		let _code: Int32
	}

	private struct FriendlyError: LocalizedError {
		var errorDescription: String? { "Already friendly." }
	}

	func testRawMessageReadsToolErrors() {
		XCTAssertEqual(InstallErrorExplainer.rawMessage(for: ToolError(_message: "Missing Pairing", _code: -7001)), "Missing Pairing (-7001)")
		XCTAssertEqual(InstallErrorExplainer.rawMessage(for: FriendlyError()), "Already friendly.")
	}

	func testKnownInstallErrors() {
		XCTAssertEqual(InstallErrorExplainer.explain("Error: ApplicationVerificationFailed: Failed to verify code signature")?.title, "iOS Couldn't Verify the App")
		XCTAssertEqual(InstallErrorExplainer.explain("MismatchedApplicationIdentifierEntitlement")?.title, "Already Installed From Another Certificate")
		XCTAssertEqual(InstallErrorExplainer.explain("DeviceOSVersionTooLow")?.title, "Needs a Newer iOS")
		XCTAssertEqual(InstallErrorExplainer.explain("Cannot find RSD adapter")?.title, "Couldn't Reach the Installer")
		XCTAssertEqual(InstallErrorExplainer.explain("Missing Pairing")?.title, "Pairing File Needed")
		XCTAssertEqual(InstallErrorExplainer.explain("The operation couldn’t be completed. (NIOCore.IOError error 1.)")?.title, "iOS Stopped Downloading the App")
		XCTAssertNil(InstallErrorExplainer.explain("Something nobody has seen before"))
	}

	func testDisplayKeepsRawDetails() {
		let shown = InstallErrorExplainer.display(for: ToolError(_message: "DeviceOSVersionTooLow", _code: 3), fallbackTitle: "Install")
		XCTAssertEqual(shown.title, "Needs a Newer iOS")
		XCTAssertTrue(shown.message.contains("DeviceOSVersionTooLow (3)"))
		let unknown = InstallErrorExplainer.display(for: ToolError(_message: "weird", _code: 1), fallbackTitle: "Install")
		XCTAssertEqual(unknown, .init(title: "Install", message: "weird (1)"))
	}
}
