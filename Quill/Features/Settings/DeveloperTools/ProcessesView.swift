#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import SwiftUI
import NimbleViews
import NimbleExtensions

struct ProcessesView: View {
	@StateObject private var _loader = DevToolLoader()
	@StateObject private var _action = DevToolAction()
	@State private var _processes: [DevRunningProcess] = []
	@State private var _energy: [UInt32: DevEnergySample] = [:]
	@State private var _appsOnly = true
	@State private var _search = ""

	private var _visible: [DevRunningProcess] {
		_processes.filter {
			($0.isApplication || !_appsOnly)
				&& (_search.isEmpty || $0.name.localizedCaseInsensitiveContains(_search) || String($0.pid).contains(_search))
		}
	}

	var body: some View {
		NBList(.localized("Processes")) {
			if _processes.isEmpty {
				DevToolPlaceholder(
					loader: _loader, emptyTitle: .localized("No Processes"), emptyImage: "cpu",
					emptyMessage: .localized("The device didn't list any."), retry: _load
				)
			} else {
				Section {
					Toggle(.localized("Only Apps"), isOn: $_appsOnly)
					TextField(.localized("Search by name or ID"), text: $_search).devToolInput()
					DevToolButton(.localized("Measure Energy Use"), systemImage: "bolt", id: "energy", action: _action, perform: _measure)
						.disabled(_visible.isEmpty)
				} footer: {
					Text(.localized("Swipe left on a process to close it. Measuring takes two seconds and covers the first 20 in the list."))
				}
				DevToolNote(text: _action.message ?? _loader.error)

				NBSection(.localized("Running"), secondary: "\(_visible.count)") {
					if _visible.isEmpty {
						Text(.localized("Nothing matches.")).foregroundStyle(.secondary)
					}
					ForEach(_visible) { _row($0) }
				}
			}
		}
		.task { await _load() }
		.refreshable { await _load() }
		.devToolFailure(_action)
	}

	private func _row(_ process: DevRunningProcess) -> some View {
		VStack(alignment: .leading, spacing: 2) {
			HStack {
				Text(process.name)
				Spacer()
				Text(String(process.pid)).monospacedDigit().foregroundStyle(.secondary)
			}
			if let sample = _energy[process.pid] {
				Text(String.localized(
					"Energy %@ · CPU %@ · Network %@",
					arguments: DeveloperToolsRules.formatEnergy(sample.total),
					DeveloperToolsRules.formatEnergy(sample.cpu),
					DeveloperToolsRules.formatEnergy(sample.networking)
				))
				.font(.footnote)
				.foregroundStyle(.secondary)
			}
		}
		// No destructive role: that takes the row away before the process is gone.
		.swipeActions {
			if process.pid != UInt32(getpid()) {
				Button(.localized("Force Close")) { _close(process, signal: SIGKILL) }.tint(.red)
				Button(.localized("Close")) { _close(process, signal: SIGTERM) }.tint(.orange)
			}
		}
	}

	private func _load() async {
		await _loader.load { try await _fetch() }
	}

	private func _fetch() async throws {
		_processes = try await DevTunnelRunner.perform(needsDiskImage: true) { try $0.runningProcesses() }
		let running = Set(_processes.map(\.pid))
		_energy = _energy.filter { running.contains($0.key) }
	}

	private func _measure() {
		let pids = _visible.prefix(20).map(\.pid)
		_action.run("energy") {
			let samples = try await DevTunnelRunner.perform(needsDiskImage: true) { try $0.sampleEnergy(pids: pids) }
			_energy = Dictionary(samples.map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
			return nil
		}
	}

	private func _close(_ process: DevRunningProcess, signal: Int32) {
		_action.run("close") {
			try await DevTunnelRunner.perform(needsDiskImage: true) { try $0.sendSignal(signal, to: process) }
			// Give it a moment to go away before listing again.
			try await Task.sleep(nanoseconds: 500_000_000)
			try? await _fetch()
			return _processes.contains(process)
				? String.localized("%@ was asked to close but is still running.", arguments: process.name)
				: String.localized("%@ was closed.", arguments: process.name)
		}
	}
}

#endif
