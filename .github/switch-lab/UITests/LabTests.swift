import XCTest

final class LabTests: XCTestCase {
	func testOld() { run("old") }
	func testNew() { run("new") }
	func testNewGrid() { run("newgrid") }

	private func run(_ variant: String) {
		let app = XCUIApplication()
		app.launchEnvironment["VARIANT"] = variant
		app.launch()
		sleep(3)
		shot(variant, "1-rest")
		drag(app, from: 0.70, to: 0.62, speed: 60)
		shot(variant, "2-small-up")
		drag(app, from: 0.75, to: 0.35, speed: 120)
		shot(variant, "3-scrolled")
		drag(app, from: 0.45, to: 0.53, speed: 60)
		drag(app, from: 0.45, to: 0.80, speed: 120)
		shot(variant, "4-back")
		drag(app, from: 0.40, to: 0.75, speed: 150)
		shot(variant, "5-pulled")
		drag(app, from: 0.80, to: 0.30, speed: 500)
		drag(app, from: 0.40, to: 0.55, speed: 40)
		drag(app, from: 0.55, to: 0.45, speed: 40)
		shot(variant, "6-end")
	}

	private func drag(_ app: XCUIApplication, from: CGFloat, to: CGFloat, speed: CGFloat) {
		let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
		let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to))
		start.press(forDuration: 0.05, thenDragTo: end, withVelocity: XCUIGestureVelocity(speed), thenHoldForDuration: 0.4)
		sleep(1)
	}

	private func shot(_ variant: String, _ name: String) {
		let data = XCUIScreen.main.screenshot().pngRepresentation
		try? data.write(to: URL(fileURLWithPath: "/tmp/lab/\(variant)-\(name).png"))
	}
}
