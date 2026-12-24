import AppIntents
import Foundation

/// A link from a Control Center control, waiting for the app to open it.
@MainActor
final class ControlLinks: ObservableObject {
	static let shared = ControlLinks()
	@Published var pending: URL?
	private init() {}
}

// The widget extension declares an intent with this same name and parameter (QuillControls.swift).
// Because the app has it too and it opens the app, iOS runs this version inside Quill.
// Handing over the link here avoids OpenURLIntent, which only opens https universal links.
@available(iOS 18.0, *)
struct OpenQuillLinkIntent: AppIntent {
	static var title: LocalizedStringResource = "Open Quill"
	static var isDiscoverable = false
	static var openAppWhenRun = true

	@Parameter(title: "Link")
	var link: String

	init() {}

	@MainActor
	func perform() async throws -> some IntentResult {
		ControlLinks.shared.pending = URL(string: link)
		return .result()
	}
}
