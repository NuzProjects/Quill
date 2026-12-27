import XCTest

final class ReproTests: XCTestCase {
	let app = XCUIApplication(bundleIdentifier: "dev.madebynuz.dev.feather")

	func shot(_ name: String) {
		sleep(2)
		let image = XCUIScreen.main.screenshot().image
		let size = CGSize(width: image.size.width * 0.8, height: image.size.height * 0.8)
		let format = UIGraphicsImageRendererFormat()
		format.scale = 1
		let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
		print("SHOT \(name) \(small.jpegData(compressionQuality: 0.35)!.base64EncodedString())")
	}

	var title: XCUIElement { app.navigationBars["WireGuard"] }

	func open() {
		let button = app.buttons["Set Up WireGuard"].firstMatch
		XCTAssertTrue(button.waitForExistence(timeout: 20), app.debugDescription)
		button.tap()
		XCTAssertTrue(title.waitForExistence(timeout: 10), app.debugDescription)
	}

	func close(_ step: String) {
		let x = title.buttons.firstMatch
		print("STEP \(step) x=\(x.debugDescription)")
		x.tap()
		sleep(3)
		print("RESULT \(step) sheetStillOpen=\(title.exists)")
		shot("after-x-\(step)")
		if title.exists {
			title.swipeDown(velocity: .fast)
			sleep(2)
			print("RESULT \(step) sheetStillOpenAfterSwipe=\(title.exists)")
		}
	}

	func testCloseButton() {
		app.launch()
		let segment = app.buttons["My iPhone"].firstMatch
		XCTAssertTrue(segment.waitForExistence(timeout: 30), app.debugDescription)
		sleep(45)
		shot("launch")
		segment.tap()
		shot("my-iphone")
		open(); shot("sheet"); close("fresh")

		open()
		let toggle = app.switches.firstMatch
		toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
		sleep(2)
		shot("toggled-on")
		close("toggled")

		open()
		let add = app.buttons["Add Quill Tunnel to WireGuard"].firstMatch
		if add.waitForExistence(timeout: 10) {
			add.tap()
			sleep(5)
			shot("share-sheet")
			print("SHARE \(app.debugDescription)")
			let shareClose = app.buttons.matching(NSPredicate(format: "label == 'Close' OR identifier == 'header.closeButton'"))
			print("SHARE closeButtons=\(shareClose.count)")
			if let hit = shareClose.allElementsBoundByIndex.last(where: { $0.isHittable }) {
				hit.tap()
				sleep(3)
				shot("after-share-close")
			}
			close("after-share")
			if title.exists { close("after-share-second-tap") }
		}
	}
}
