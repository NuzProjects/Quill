#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import SwiftUI
import NimbleViews
import NimbleExtensions

@MainActor
private final class LiveConsoleModel: ObservableObject {
	enum State { case stopped, connecting, streaming }

	@Published private(set) var state = State.stopped
	@Published private(set) var entries: [DeveloperToolsRules.LogEntry] = []
	@Published private(set) var error: String?

	private let _console = ConsoleBuffer()
	private var _version = -1
	private var _activity: DevActivity?

	func setFilter(_ filter: ConsoleBuffer.Filter) {
		_console.setFilter(filter)
		_refresh()
	}

	func clear() {
		_console.clear()
		_refresh()
	}

	func start() {
		guard _activity == nil else { return }
		let activity = DevActivity(isEndless: true)
		_activity = activity
		state = .connecting
		error = nil
		clear()

		let console = _console
		Task {
			do {
				try await DevTunnelRunner.perform(activity: activity) { try $0.streamLogs(into: console, activity: activity) }
			} catch {
				if _activity === activity { self.error = error.localizedDescription }
			}
			if _activity === activity { stop() }
		}
		// The screen asks for news at its own pace, so a busy device can't flood it.
		Task {
			while _activity === activity {
				if state == .connecting, activity.isStarted { state = .streaming }
				_refresh()
				try? await Task.sleep(nanoseconds: 300_000_000)
			}
		}
	}

	func stop() {
		_activity?.stop()
		_activity = nil
		state = .stopped
		_refresh()
	}

	private func _refresh() {
		guard let news = _console.snapshot(after: _version) else { return }
		_version = news.version
		entries = news.entries.reversed()
	}
}

struct LiveConsoleView: View {
	private static let _levels = ["Debug", "Info", "Notice", "Error", "Fault"]

	@StateObject private var _model = LiveConsoleModel()
	@StateObject private var _action = DevToolAction()
	@State private var _query = ""
	@State private var _pid = ""
	@State private var _level = "Debug"

	private var _filter: ConsoleBuffer.Filter {
		.init(query: _query, pid: UInt32(_pid.trimmingCharacters(in: .whitespaces)), minimumLevel: _level)
	}

	var body: some View {
		NBList(.localized("Live Console")) {
			Section {
				Button {
					if _model.state == .stopped { _model.start() } else { _model.stop() }
				} label: {
					HStack {
						Label(
							_model.state == .stopped ? String.localized("Start") : String.localized("Stop"),
							systemImage: _model.state == .stopped ? "play.fill" : "stop.fill"
						)
						if _model.state == .connecting {
							Spacer()
							ProgressView()
						}
					}
				}
				TextField(.localized("Filter by text, app or subsystem"), text: $_query).devToolInput()
				TextField(.localized("Process ID"), text: $_pid).keyboardType(.numberPad)
				Picker(.localized("Lowest Level"), selection: $_level) {
					ForEach(Self._levels, id: \.self) { Text($0).tag($0) }
				}
			} footer: {
				Text(.localized("Shows the newest 300 lines that match."))
			}
			DevToolNote(text: _model.error)

			NBSection(.localized("Logs")) {
				if _model.entries.isEmpty {
					Text(_model.state == .stopped ? String.localized("Nothing here yet.") : String.localized("Waiting for logs…"))
						.foregroundStyle(.secondary)
				}
				ForEach(_model.entries) { _row($0) }
			}
		}
		.toolbar {
			ToolbarItem(placement: .topBarTrailing) {
				Menu {
					Button(.localized("Share"), systemImage: "square.and.arrow.up", action: _share)
					Button(.localized("Clear"), systemImage: "trash", role: .destructive) { _model.clear() }
				} label: {
					Image(systemName: "ellipsis.circle")
				}
				.accessibilityLabel(String.localized("More"))
				.disabled(_model.entries.isEmpty)
			}
		}
		.onChange(of: _filter) { _model.setFilter($0) }
		.onDisappear { _model.stop() }
		.devToolFailure(_action)
	}

	private func _row(_ entry: DeveloperToolsRules.LogEntry) -> some View {
		VStack(alignment: .leading, spacing: 2) {
			HStack {
				Text(verbatim: "\(entry.process) (\(entry.pid))").fontWeight(.semibold)
				Spacer()
				Text(entry.level)
					.foregroundStyle(entry.level == "Error" || entry.level == "Fault" ? Color.red : Color.secondary)
			}
			.font(.caption)
			if let subsystem = entry.subsystem, !subsystem.isEmpty {
				Text(subsystem).font(.caption2).foregroundStyle(.secondary)
			}
			Text(entry.message)
				.font(.system(.caption, design: .monospaced))
				.lineLimit(8)
		}
		.contextMenu {
			Button(.localized("Copy"), systemImage: "doc.on.doc") { UIPasteboard.general.string = entry.message }
		}
	}

	private func _share() {
		let entries = _model.entries
		_action.run("share") {
			let text = entries.reversed().map {
				"\($0.timestamp.formatted(.iso8601)) [\($0.level)] \($0.process)(\($0.pid)): \($0.message)"
			}.joined(separator: "\n")
			let url = try DevExport.newFile(named: "console.log")
			try text.write(to: url, atomically: true, encoding: .utf8)
			UIActivityViewController.show(activityItems: [url])
			return nil
		}
	}
}

#endif
