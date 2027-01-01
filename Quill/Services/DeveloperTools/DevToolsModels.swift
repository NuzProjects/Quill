#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import Foundation

struct DevInstalledApp: Identifiable, Equatable, Sendable {
	var id: String { bundleID }
	let bundleID: String
	let name: String
	let isDebuggable: Bool
}

struct DevConditionGroup: Identifiable, Equatable, Sendable {
	struct Profile: Identifiable, Equatable, Sendable {
		var id: String { identifier }
		let identifier: String
		let description: String
	}

	var id: String { identifier }
	let identifier: String
	let profiles: [Profile]
}

struct DevRunningProcess: Identifiable, Equatable, Sendable {
	var id: UInt32 { pid }
	let pid: UInt32
	let name: String
	let executable: String
	let isApplication: Bool
}

struct DevEnergySample: Identifiable, Equatable, Sendable {
	var id: UInt32 { pid }
	let pid: UInt32
	let total: Double
	let cpu: Double
	let gpu: Double
	let networking: Double
	let display: Double
	let location: Double
}

struct DevDeviceInfo: Equatable, Sendable {
	var model: String?
	var version: String?
	var build: String?
	var hardware: String?
	var architecture: String?
	var battery = DeveloperToolsRules.Battery()
}

struct DevFile: Identifiable, Equatable, Sendable {
	var id: String { name }
	let name: String
	let isFolder: Bool
	let size: Int64
	/// Only for sorting: bigger is newer.
	let modified: Int64
}

/// Whose files a file screen shows.
enum DevFileSource: Hashable, Sendable {
	case app(AppDataApp)
	case crashReports

	/// Apps that only share Documents don't let their top folder be listed.
	var root: String {
		switch self {
		case .app(let app): return app.access == .full ? "" : "Documents"
		case .crashReports: return ""
		}
	}
}

/// The last thing each screen loaded, so it's there right away when you come back. The screens
/// still load again each time. Nothing is saved for the next launch, because it would be wrong by then.
@MainActor
final class DevToolsCache: ObservableObject {
	static let shared = DevToolsCache()

	@Published var apps: [DevInstalledApp] = []
	@Published var fileApps: [AppDataApp] = []
	@Published var conditions: [DevConditionGroup] = []
	@Published var deviceInfo: DevDeviceInfo?

	private init() {
		// 1.4.6 Beta 4 saved these between launches.
		for key in ["installedApps", "conditionGroups", "activeCondition", "deviceSummary", "lastLocationStatus"] {
			UserDefaults.standard.removeObject(forKey: "Quill.DevTools." + key)
		}
	}
}

/// Files on their way to the share sheet. Each gets its own folder, so names can't clash.
enum DevExport {
	private static let folder: URL = {
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("DeveloperTools", isDirectory: true)
		// Left over from the last launch.
		try? FileManager.default.removeItem(at: url)
		return url
	}()

	static func newFile(named name: String) throws -> URL {
		let parent = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
		try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
		let safe = (name as NSString).lastPathComponent
		return parent.appendingPathComponent(["", ".", "..", "/"].contains(safe) ? "file" : safe)
	}
}

#endif
