import XCTest
@testable import QuillCore

final class DiscoverRulesTests: XCTestCase {
	private func category(_ declared: String?, _ name: String, _ subtitle: String? = nil) -> DiscoverCategory {
		DiscoverCategory.classify(declared: declared, name: name, subtitle: subtitle)
	}

	func testDeclaredCategoryWins() {
		XCTAssertEqual(category("photo-video", "Spotify"), .photoVideo)
		XCTAssertEqual(category("Social", "Thing"), .social)
		XCTAssertEqual(category("games", "Mario", "A platformer"), .games)
	}

	func testGuessesWhenTheSourceDoesNotSay() {
		XCTAssertEqual(category(nil, "YouTube Plus"), .entertainment)
		XCTAssertEqual(category("other", "Spotify++"), .music)
		XCTAssertEqual(category(nil, "Delta", "Game emulator"), .emulators)
		XCTAssertEqual(category("games", "PPSSPP"), .emulators)
		XCTAssertEqual(category(nil, "Mystery App"), .other)
		// Whole words only: "Profile" is not "file".
		XCTAssertEqual(category(nil, "Profile"), .other)
	}

	private func fields(_ name: String, developer: String? = nil, details: String? = nil) -> DiscoverSearchFields {
		DiscoverSearchFields(name: name, developer: developer, identifier: "com.example.app", details: [details])
	}

	func testSearchRanking() throws {
		let exact = try XCTUnwrap(fields("Delta").score("delta"))
		let prefix = try XCTUnwrap(fields("Delta Lite").score("delta"))
		let described = try XCTUnwrap(fields("Other", details: "like delta").score("delta"))
		XCTAssertGreaterThan(exact, prefix)
		XCTAssertGreaterThan(prefix, described)
	}

	func testSearchNeedsEveryWordAndForgivesOneTypo() {
		XCTAssertNotNil(fields("YouTube Plus").score("plus youtube"))
		XCTAssertNotNil(fields("YouTube Plus").score("youtubeplus"))
		XCTAssertNotNil(fields("Spotify").score("spotfy"))
		XCTAssertNotNil(fields("Spotify").score("sptoify"))
		XCTAssertNotNil(fields("Pokémon").score("pokemon"))
		XCTAssertNotNil(fields("App", developer: "NuzFlame").score("nuzflame"))
		XCTAssertNil(fields("YouTube Plus").score("youtube music"))
		XCTAssertNil(fields("Spotify").score("   "))
	}

	func testMergeKeepsNewestAndCountsSources() {
		let old = Date(timeIntervalSince1970: 0)
		let new = Date(timeIntervalSince1970: 100)
		let key = DiscoverMerge.key(identifier: "com.a", name: "A")
		let tweaked = DiscoverMerge.key(identifier: "com.a", name: "A Plus")
		let merged = DiscoverMerge.merge([
			(key, old, "one"),
			(tweaked, old, "one"),
			(key, new, "two"),
			(nil, nil, "one"),
			(nil, nil, "two")
		])
		XCTAssertEqual(merged.map(\.index), [2, 1, 3, 4])
		XCTAssertEqual(merged.map(\.sources), [2, 1, 1, 1])
	}

	func testOnlyAppsAddedLaterAreNew() {
		var history = DiscoverHistory()
		let start = Date(timeIntervalSince1970: 1_000_000)
		XCTAssertTrue(history.record(source: "s", apps: ["a"], now: start))
		XCTAssertNil(history.newSince(source: "s", app: "a", now: start))

		let later = start.addingTimeInterval(60)
		XCTAssertTrue(history.record(source: "s", apps: ["a", "b"], now: later))
		XCTAssertNil(history.newSince(source: "s", app: "a", now: later))
		XCTAssertEqual(history.newSince(source: "s", app: "b", now: later), later)
		XCTAssertFalse(history.record(source: "s", apps: ["a", "b"], now: later))
		XCTAssertNil(history.newSince(source: "s", app: "b", now: later.addingTimeInterval(DiscoverHistory.newFor)))
	}
}
