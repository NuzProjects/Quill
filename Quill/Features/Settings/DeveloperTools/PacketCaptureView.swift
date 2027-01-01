#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import SwiftUI
import NimbleViews
import NimbleExtensions

@MainActor
private final class PacketCaptureModel: ObservableObject {
	enum State { case stopped, connecting, capturing }

	@Published private(set) var state = State.stopped
	@Published private(set) var count = 0
	@Published private(set) var message: String?

	private var _activity: DevActivity?
	private var _file: URL?

	func start(limit: Int) {
		guard _activity == nil else { return }
		let activity = DevActivity(isEndless: true)
		do {
			let file = try DevExport.newFile(named: "capture.pcap")
			_file = file
			_activity = activity
			state = .connecting
			count = 0
			message = nil

			Task {
				do {
					try await DevTunnelRunner.perform(activity: activity) {
						try $0.capturePackets(to: file, limit: limit, activity: activity)
					}
					_finish(activity)
				} catch {
					_finish(activity, error: error)
				}
			}
			Task {
				while _activity === activity {
					if state == .connecting, activity.isStarted { state = .capturing }
					count = activity.count
					try? await Task.sleep(nanoseconds: 300_000_000)
				}
			}
		} catch {
			message = error.localizedDescription
		}
	}

	/// The capture only notices with the next packet, which may never come, so don't wait for it long.
	func stop() {
		guard let activity = _activity else { return }
		activity.stop()
		Task {
			try? await Task.sleep(nanoseconds: 1_000_000_000)
			_finish(activity)
		}
	}

	func cancel() {
		_activity?.stop()
		_activity = nil
		state = .stopped
	}

	private func _finish(_ activity: DevActivity, error: Error? = nil) {
		guard _activity === activity else { return }
		_activity = nil
		state = .stopped
		count = activity.count
		if let error {
			message = error.localizedDescription
		} else if count > 0, let _file {
			message = .localized("Saved %@ packets.", arguments: String(count))
			UIActivityViewController.show(activityItems: [_file])
		} else {
			message = .localized("No packets were captured.")
		}
	}
}

struct PacketCaptureView: View {
	@StateObject private var _model = PacketCaptureModel()
	@State private var _limit = 500

	var body: some View {
		NBList(.localized("Packet Capture")) {
			Section {
				Picker(.localized("Stop After"), selection: $_limit) {
					ForEach([500, 1000, 5000, 20000], id: \.self) { limit in
						Text(String.localized("%@ packets", arguments: limit.formatted())).tag(limit)
					}
				}
				.disabled(_model.state != .stopped)
				Button {
					if _model.state == .stopped { _model.start(limit: _limit) } else { _model.stop() }
				} label: {
					HStack {
						Label(
							_model.state == .stopped ? String.localized("Start") : String.localized("Stop and Share"),
							systemImage: _model.state == .stopped ? "record.circle" : "stop.fill"
						)
						Spacer()
						switch _model.state {
						case .stopped: EmptyView()
						case .connecting: ProgressView()
						case .capturing: Text(_model.count.formatted()).monospacedDigit().foregroundStyle(.secondary)
						}
					}
				}
			} footer: {
				Text(.localized("Records this device's network traffic to a file you can open in Wireshark. That includes Quill's own connection."))
			}
			DevToolNote(text: _model.message)
		}
		.onDisappear { _model.cancel() }
	}
}

#endif
