import Foundation

/// Sources the person pinned, which stay at the top of the list.
final class PinnedSources: ObservableObject {
	static let shared = PinnedSources()

	private let _key = "Quill.pinnedSources"

	@Published private(set) var urls: Set<String>

	private init() {
		urls = Set(UserDefaults.standard.stringArray(forKey: _key) ?? [])
	}

	func contains(_ url: URL?) -> Bool {
		url.map { urls.contains($0.absoluteString) } ?? false
	}

	func toggle(_ url: URL?) {
		guard let url = url?.absoluteString else { return }
		if urls.remove(url) == nil { urls.insert(url) }
		UserDefaults.standard.set(Array(urls), forKey: _key)
	}
}
