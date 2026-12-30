import Foundation

/// Per-bundle-ID saved signing presets and launch configurations for power users.
final class SigningPresets: ObservableObject {
	static let shared = SigningPresets()

	struct LaunchConfig: Codable, Equatable {
		var arguments: String = ""
		var environment: String = ""
	}

	private let _presetsKey = "Quill.signingPresets"
	private let _launchKey = "Quill.launchConfigs"
	private let _defaults = UserDefaults.standard

	@Published private(set) var presets: [String: Options] = [:]
	@Published private(set) var launchConfigs: [String: LaunchConfig] = [:]

	private init() {
		if let data = _defaults.data(forKey: _presetsKey),
		   let decoded = try? JSONDecoder().decode([String: Options].self, from: data) {
			presets = decoded
		}
		if let data = _defaults.data(forKey: _launchKey),
		   let decoded = try? JSONDecoder().decode([String: LaunchConfig].self, from: data) {
			launchConfigs = decoded
		}
	}

	func preset(for bundleID: String?) -> Options? {
		guard let bundleID, !bundleID.isEmpty else { return nil }
		return presets[bundleID]
	}

	func save(_ options: Options, for bundleID: String) {
		guard !bundleID.isEmpty else { return }
		presets[bundleID] = options
		_persistPresets()
	}

	func remove(for bundleID: String) {
		presets.removeValue(forKey: bundleID)
		_persistPresets()
	}

	func launchConfig(for bundleID: String) -> LaunchConfig {
		launchConfigs[bundleID] ?? LaunchConfig()
	}

	func saveLaunchConfig(_ config: LaunchConfig, for bundleID: String) {
		guard !bundleID.isEmpty else { return }
		if config.arguments.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
			config.environment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
			launchConfigs.removeValue(forKey: bundleID)
		} else {
			launchConfigs[bundleID] = config
		}
		if let data = try? JSONEncoder().encode(launchConfigs) {
			_defaults.set(data, forKey: _launchKey)
		}
	}

	private func _persistPresets() {
		if let data = try? JSONEncoder().encode(presets) {
			_defaults.set(data, forKey: _presetsKey)
		}
	}
}
