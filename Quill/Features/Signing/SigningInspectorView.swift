import SwiftUI
import NimbleViews

/// Mach-O and bundle tree inspector shown before signing.
struct SigningInspectorView: View {
	var app: AppInfoPresentable

	@State private var _machO: DeveloperToolsRules.MachOInfo?
	@State private var _plugins: [String] = []
	@State private var _debugBundles: [String] = []
	@State private var _loaded = false

	var body: some View {
		NBList(.localized("Mach-O Inspector")) {
			if !_loaded {
				ProgressView().frame(maxWidth: .infinity)
			} else if let info = _machO {
				NBSection(.localized("Binary")) {
					LabeledContent(.localized("Architectures"), value: info.architectures.joined(separator: ", "))
					LabeledContent(.localized("Minimum iOS"), value: info.minimumOS ?? String.localized("Unknown"))
					LabeledContent(.localized("SDK Version"), value: info.sdkVersion ?? String.localized("Unknown"))
					LabeledContent(.localized("Encrypted"), value: info.isEncrypted ? String.localized("Yes") : String.localized("No"))
					LabeledContent(.localized("Code Signature"), value: info.hasCodeSignature ? String.localized("Present") : String.localized("None"))
				}

				if !info.rpaths.isEmpty {
					NBSection(.localized("Rpaths"), secondary: "\(info.rpaths.count)") {
						ForEach(info.rpaths, id: \.self) { path in
							Text(path).font(.caption.monospaced()).textSelection(.enabled)
						}
					}
				}

				if !info.linkedLibraries.isEmpty {
					NBSection(.localized("Linked Libraries"), secondary: "\(info.linkedLibraries.count)") {
						ForEach(info.linkedLibraries, id: \.self) { lib in
							Text(lib).font(.caption.monospaced()).textSelection(.enabled)
						}
					}
				}

				if !_plugins.isEmpty {
					NBSection(.localized("PlugIns & Bundles"), secondary: "\(_plugins.count)") {
						ForEach(_plugins, id: \.self) { item in
							Text(item).font(.caption.monospaced())
						}
					}
				}

				if !_debugBundles.isEmpty {
					NBSection(.localized("Debug Artifacts"), secondary: "\(_debugBundles.count)") {
						ForEach(_debugBundles, id: \.self) { item in
							Text(item).font(.caption.monospaced()).foregroundStyle(.orange)
						}
					}
				}
			} else {
				Text(.localized("Couldn't read the app's executable."))
					.foregroundStyle(.secondary)
			}
		}
		.task { await _load() }
	}

	private func _load() async {
		guard let directory = Storage.shared.getAppDirectory(for: app) else {
			_loaded = true
			return
		}
		let result = await Task.detached(priority: .userInitiated) { () -> (DeveloperToolsRules.MachOInfo?, [String], [String]) in
			let fm = FileManager.default
			var machO: DeveloperToolsRules.MachOInfo?
			if let execURL = Bundle(url: directory)?.executableURL,
			   let data = try? Data(contentsOf: execURL, options: .mappedIfSafe) {
				machO = DeveloperToolsRules.inspectMachO(data)
			}
			var plugins: [String] = []
			var debugs: [String] = []
			if let enumerator = fm.enumerator(atPath: directory.path) {
				while let rel = enumerator.nextObject() as? String {
					if DeveloperToolsRules.isDebugSymbolBundle(rel) {
						debugs.append(rel)
						enumerator.skipDescendants()
					} else if DeveloperToolsRules.isRewritablePluginBundle(rel) {
						plugins.append(rel)
						enumerator.skipDescendants()
					}
				}
			}
			return (machO, plugins.sorted(), debugs.sorted())
		}.value
		_machO = result.0
		_plugins = result.1
		_debugBundles = result.2
		_loaded = true
	}
}
