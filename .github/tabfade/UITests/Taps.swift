import XCTest

final class Taps: XCTestCase {
	func testTaps() {
		for mode in ["page", "layer", "none"] {
			let app = XCUIApplication()
			app.launchEnvironment = ["MODE": mode, "LOG": "/tmp/tabfade.log"]
			app.launch()
			sleep(5)
			// Settings, back to Library, then Settings again, with time for the pictures.
			for tab in ["Settings", "Library", "Settings", "Library"] {
				app.tabBars.buttons[tab].tap()
				sleep(14)
			}
			app.terminate()
		}
	}
}
