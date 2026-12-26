import XCTest

final class Taps: XCTestCase {
	var app: XCUIApplication!
	func tab(_ name: String) { app.tabBars.buttons[name].tap(); sleep(2) }
	func shot(_ name: String) {
		try! XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/shots/\(name).png"))
	}
	func row(_ page: String, _ n: Int) -> XCUIElement { app.buttons["\(page) row \(n)"] }

	func testTaps() {
		app = XCUIApplication()
		app.launch()
		sleep(5)
		for (number, page) in ["Library", "Settings", "Sources"].enumerated() {
			tab(page)
			let rest = row(page, 0).frame.minY
			shot("\(number)0-\(page)-rest")
			app.swipeUp(); app.swipeUp(); sleep(2)
			shot("\(number)1-\(page)-scrolled")
			tab(page == "Library" ? "Settings" : "Library")
			tab(page)
			shot("\(number)2-\(page)-back")
			XCTAssertTrue(row(page, 0).exists && row(page, 0).isHittable, "\(page) is not at its top")
			XCTAssertEqual(row(page, 0).frame.minY, rest, accuracy: 2, "\(page) top moved")
			// Push a page, leave, come back: at the first page again, and it can be pushed again.
			row(page, 2).tap(); sleep(2)
			XCTAssertTrue(app.staticTexts["Pushed page"].exists)
			tab(page == "Library" ? "Settings" : "Library")
			tab(page)
			shot("\(number)3-\(page)-popped")
			XCTAssertFalse(app.staticTexts["Pushed page"].exists, "\(page) kept the pushed page")
			XCTAssertEqual(row(page, 0).frame.minY, rest, accuracy: 2, "\(page) top moved after a pop")
			row(page, 2).tap(); sleep(2)
			shot("\(number)4-\(page)-repush")
			XCTAssertTrue(app.staticTexts["Pushed page"].exists, "\(page) cannot push again")
			tab(page == "Library" ? "Settings" : "Library")
			tab(page)
		}
	}
}
