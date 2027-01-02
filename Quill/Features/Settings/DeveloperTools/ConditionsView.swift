#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import SwiftUI
import NimbleViews
import NimbleExtensions

struct ConditionsView: View {
	@ObservedObject private var _simulator = DevSimulator.shared
	@ObservedObject private var _cache = DevToolsCache.shared
	@StateObject private var _loader = DevToolLoader()
	@StateObject private var _action = DevToolAction()

	var body: some View {
		NBList(.localized("Network & Temperature")) {
			if _cache.conditions.isEmpty {
				DevToolPlaceholder(
					loader: _loader, emptyTitle: .localized("Nothing to Simulate"), emptyImage: "thermometer.medium",
					emptyMessage: .localized("This device doesn't offer any conditions."), retry: _load
				)
			} else {
				Section {
					Button { _turnOff() } label: {
						_label(.localized("Off"), detail: nil, id: "off", isOn: _simulator.condition == nil)
					}
					.disabled(_action.isBusy || _simulator.condition == nil)
				} footer: {
					Text(_simulator.conditionNotice ?? .localized("Makes the whole device act as if the network is slow or the device is hot. Lasts until you turn it off or close Quill."))
				}
				ForEach(_cache.conditions) { group in
					NBSection(DeveloperToolsRules.conditionTitle(group.identifier)) {
						ForEach(group.profiles) { _row($0, in: group) }
					}
				}
				DevToolNote(text: _loader.error)
			}
		}
		.task { await _load() }
		.refreshable { await _load() }
		.devToolFailure(_action)
	}

	private func _row(_ profile: DevConditionGroup.Profile, in group: DevConditionGroup) -> some View {
		let condition = DevSimulator.Condition(group: group.identifier, profile: profile.identifier)
		return Button {
			_action.run(profile.identifier) {
				try await _simulator.setCondition(condition)
				return nil
			}
		} label: {
			_label(
				DeveloperToolsRules.conditionTitle(profile.identifier), detail: profile.description,
				id: profile.identifier, isOn: _simulator.condition == condition
			)
		}
		.disabled(_action.isBusy || _simulator.condition == condition)
	}

	private func _label(_ title: String, detail: String?, id: String, isOn: Bool) -> some View {
		HStack {
			VStack(alignment: .leading, spacing: 2) {
				Text(title).foregroundStyle(Color.primary)
				if let detail, !detail.isEmpty {
					Text(detail).font(.footnote).foregroundStyle(Color.secondary)
				}
			}
			Spacer()
			if _action.running == id {
				ProgressView()
			} else if isOn {
				Image(systemName: "checkmark").foregroundStyle(.tint)
					.accessibilityLabel(String.localized("Selected"))
			}
		}
	}

	private func _turnOff() {
		_action.run("off") {
			await _simulator.clearCondition()
			return nil
		}
	}

	private func _load() async {
		// They don't change while Quill is open.
		guard _cache.conditions.isEmpty else { return }
		await _loader.load {
			_cache.conditions = try await DevTunnelRunner.perform(needsDiskImage: true) { try $0.availableConditions() }
		}
	}
}

#endif
