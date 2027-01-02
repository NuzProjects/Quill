import XCTest
@testable import QuillCore

final class IconRulesTests: XCTestCase {
	func testIconFiles() {
		XCTAssertEqual(IconRules.iconName(file: "AppIcon60x60@2x.png"), "AppIcon60x60")
		XCTAssertEqual(IconRules.iconName(file: "AppIcon76x76@2x~ipad.png"), "AppIcon76x76")
		XCTAssertEqual(IconRules.iconName(file: "Icon-1024.PNG"), "Icon-1024")
	}

	func testOtherImages() {
		XCTAssertNil(IconRules.iconName(file: "tab_icon.png"))
		XCTAssertNil(IconRules.iconName(file: "AppIcon.jpg"))
	}
}
