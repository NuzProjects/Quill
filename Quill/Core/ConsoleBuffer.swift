import Foundation

/// Holds the newest device logs for Live Console. The device can send thousands of lines a second,
/// so the stream writes here from its own thread and the screen reads a copy a few times a second.
///
/// The filter runs on the way in: matching lines stay, however much else is logged in between.
final class ConsoleBuffer: @unchecked Sendable {
	struct Filter: Equatable, Sendable {
		var query = ""
		var pid: UInt32?
		var minimumLevel: String?

		func matches(_ entry: DeveloperToolsRules.LogEntry) -> Bool {
			DeveloperToolsRules.matches(entry, query: query, pidFilter: pid, minimumLevel: minimumLevel)
		}
	}

	private let lock = NSLock()
	private let recentLimit: Int
	private let visibleLimit: Int
	private var recent: [DeveloperToolsRules.LogEntry] = []
	private var visible: [DeveloperToolsRules.LogEntry] = []
	private var filter = Filter()
	private var version = 0

	init(recentLimit: Int = 3000, visibleLimit: Int = 300) {
		self.recentLimit = recentLimit
		self.visibleLimit = visibleLimit
	}

	func append(_ entry: DeveloperToolsRules.LogEntry) {
		lock.lock()
		defer { lock.unlock() }
		recent.append(entry)
		// Trimmed in blocks, because removing from the front moves everything after it.
		if recent.count >= recentLimit * 2 { recent.removeFirst(recent.count - recentLimit) }
		guard filter.matches(entry) else { return }
		visible.append(entry)
		if visible.count >= visibleLimit * 2 { visible.removeFirst(visible.count - visibleLimit) }
		version += 1
	}

	/// Also looks back through recent lines that the old filter hid.
	func setFilter(_ new: Filter) {
		lock.lock()
		defer { lock.unlock() }
		guard new != filter else { return }
		filter = new
		visible = Array(recent.lazy.filter(new.matches).suffix(visibleLimit))
		version += 1
	}

	func clear() {
		lock.lock()
		defer { lock.unlock() }
		recent.removeAll()
		visible.removeAll()
		version += 1
	}

	/// The newest matching lines, oldest first. Nil if nothing changed since `seen`.
	func snapshot(after seen: Int) -> (version: Int, entries: [DeveloperToolsRules.LogEntry])? {
		lock.lock()
		defer { lock.unlock() }
		guard version != seen else { return nil }
		return (version, Array(visible.suffix(visibleLimit)))
	}
}
