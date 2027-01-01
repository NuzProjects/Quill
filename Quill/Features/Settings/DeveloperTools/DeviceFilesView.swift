#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import SwiftUI
import NimbleViews
import NimbleExtensions

/// Installed apps whose files can be opened.
struct AppFilesView: View {
	@ObservedObject private var _cache = DevToolsCache.shared
	@StateObject private var _loader = DevToolLoader()

	var body: some View {
		NBList(.localized("App Files")) {
			if _cache.fileApps.isEmpty {
				DevToolPlaceholder(
					loader: _loader, emptyTitle: .localized("No Apps"), emptyImage: "square.dashed",
					emptyMessage: .localized("None of your installed apps let their files be read."), retry: _load
				)
			} else {
				Section {
					ForEach(_cache.fileApps) { app in
						NavigationLink {
							DeviceFilesView(title: app.name, source: .app(app))
						} label: {
							VStack(alignment: .leading, spacing: 2) {
								Text(app.name)
								Text(app.access == .full ? String.localized("All files") : String.localized("Documents only"))
									.font(.footnote)
									.foregroundStyle(.secondary)
							}
						}
					}
				}
				DevToolNote(text: _loader.error)
			}
		}
		.task { await _load() }
		.refreshable { await _load() }
	}

	private func _load() async {
		await _loader.load {
			_cache.fileApps = try await DevTunnelRunner.perform(timeout: 40) { try $0.appDataApps() }
		}
	}
}

/// Crash reports are files too, plus a button for the big one.
struct CrashReportsView: View {
	@StateObject private var _action = DevToolAction()
	@State private var _activity: DevActivity?

	var body: some View {
		DeviceFilesView(title: .localized("Crash Reports"), source: .crashReports) {
			Section {
				DevToolButton(.localized("Create Sysdiagnose"), systemImage: "doc.zipper", id: "sysdiagnose", action: _action, perform: _capture)
				if let _activity, _action.isBusy {
					TimelineView(.periodic(from: .now, by: 1)) { _ in
						Text(_status(_activity)).foregroundStyle(.secondary).monospacedDigit()
					}
				}
			} footer: {
				Text(.localized("A full report of everything the device logged. It takes several minutes and can be over 1 GB. Keep Quill open until it's done."))
			}
		}
		.devToolFailure(_action)
	}

	private func _status(_ activity: DevActivity) -> String {
		guard activity.count > 0 else { return .localized("Collecting logs…") }
		let saved = DeveloperToolsRules.formatByteCount(Int64(activity.count))
		guard activity.total > 0 else { return saved }
		return .localized("%@ of %@", arguments: saved, DeveloperToolsRules.formatByteCount(Int64(activity.total)))
	}

	private func _capture() {
		let activity = DevActivity()
		_activity = activity
		_action.run("sysdiagnose") {
			// The transfer breaks off if the screen locks.
			let couldSleep = !UIApplication.shared.isIdleTimerDisabled
			UIApplication.shared.isIdleTimerDisabled = true
			defer { if couldSleep { UIApplication.shared.isIdleTimerDisabled = false } }
			let url = try await DevTunnelRunner.perform(needsDiskImage: true, timeout: 15 * 60, activity: activity) {
				try $0.captureSysdiagnose(activity: activity)
			}
			UIActivityViewController.show(activityItems: [url])
			return nil
		}
	}
}

/// One folder on the device.
struct DeviceFilesView<Header: View>: View {
	let title: String
	let source: DevFileSource
	let path: String
	private let _header: Header

	@StateObject private var _loader = DevToolLoader()
	@StateObject private var _action = DevToolAction()
	@State private var _files: [DevFile] = []
	@State private var _renaming: DevFile?
	@State private var _deleting: DevFile?
	@State private var _newName = ""

	init(title: String, source: DevFileSource, path: String? = nil, @ViewBuilder header: () -> Header) {
		self.title = title
		self.source = source
		self.path = path ?? source.root
		_header = header()
	}

	var body: some View {
		NBList(title) {
			_header
			if _files.isEmpty {
				DevToolPlaceholder(
					loader: _loader, emptyTitle: .localized("Nothing Here"), emptyImage: "folder",
					emptyMessage: .localized("This folder is empty."), retry: _load
				)
			} else {
				Section {
					ForEach(_files) { _row($0) }
				}
				DevToolNote(text: _loader.error)
			}
		}
		.task { await _load() }
		.refreshable { await _load() }
		.devToolFailure(_action)
		.alert(
			.localized("Rename"),
			isPresented: Binding(get: { _renaming != nil }, set: { if !$0 { _renaming = nil } }),
			presenting: _renaming
		) { file in
			TextField(.localized("Name"), text: $_newName).devToolInput()
			Button(.localized("Cancel"), role: .cancel) {}
			Button(.localized("Save")) { _rename(file) }
		}
		.alert(
			.localized("Delete This?"),
			isPresented: Binding(get: { _deleting != nil }, set: { if !$0 { _deleting = nil } }),
			presenting: _deleting
		) { file in
			Button(.localized("Delete"), role: .destructive) { _delete(file) }
			Button(.localized("Cancel"), role: .cancel) {}
		} message: { file in
			Text(file.isFolder
				? String.localized("%@ and everything in it will be deleted from your device.", arguments: file.name)
				: String.localized("%@ will be deleted from your device.", arguments: file.name))
		}
	}

	private func _row(_ file: DevFile) -> some View {
		Group {
			if file.isFolder {
				NavigationLink {
					DeviceFilesView<EmptyView>(title: file.name, source: source, path: _path(file.name))
				} label: {
					Label(file.name, systemImage: "folder").lineLimit(1).truncationMode(.middle)
				}
			} else {
				Button { _share(file) } label: {
					HStack {
						Label(file.name, systemImage: "doc")
							.foregroundStyle(.primary)
							.lineLimit(1)
							.truncationMode(.middle)
						Spacer()
						if _action.running == file.name {
							ProgressView()
						} else {
							Text(DeveloperToolsRules.formatByteCount(file.size))
								.font(.footnote)
								.foregroundStyle(.secondary)
						}
					}
				}
				.disabled(_action.isBusy)
			}
		}
		// No destructive role: that takes the row away before you've confirmed.
		.swipeActions {
			Button(.localized("Delete"), systemImage: "trash") { _deleting = file }.tint(.red)
			if source != .crashReports {
				Button(.localized("Rename"), systemImage: "pencil") {
					_newName = file.name
					_renaming = file
				}
				.tint(.blue)
			}
		}
	}

	private func _path(_ name: String) -> String { path.isEmpty ? name : path + "/" + name }

	private func _load() async {
		await _loader.load { try await _fetch() }
	}

	private func _fetch() async throws {
		let (path, source, activity) = (self.path, self.source, DevActivity())
		let files = try await DevTunnelRunner.perform(activity: activity) {
			try $0.listFolder(path, of: source, activity: activity)
		}
		_files = files.sorted {
			if $0.isFolder != $1.isFolder { return $0.isFolder }
			if source == .crashReports, !$0.isFolder, $0.modified != $1.modified { return $0.modified > $1.modified }
			return $0.name.localizedStandardCompare($1.name) == .orderedAscending
		}
	}

	private func _share(_ file: DevFile) {
		let (path, source, activity) = (_path(file.name), self.source, DevActivity())
		_action.run(file.name) {
			let url = try DevExport.newFile(named: file.name)
			try await DevTunnelRunner.perform(activity: activity) { tunnel in
				try tunnel.files(of: source).download(path, to: url) { activity.add($0) }
			}
			UIActivityViewController.show(activityItems: [url])
			return nil
		}
	}

	private func _delete(_ file: DevFile) {
		let (path, source) = (_path(file.name), self.source)
		_action.run(file.name) {
			try await DevTunnelRunner.perform(timeout: 60) { tunnel in
				let files = try tunnel.files(of: source)
				if file.isFolder { try files.remove(path) } else { try files.removeFile(path) }
			}
			_files.removeAll { $0.name == file.name }
			return nil
		}
	}

	private func _rename(_ file: DevFile) {
		let name = _newName.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !name.isEmpty, name != file.name else { return }
		// iOS would replace the other file without asking.
		guard !name.contains("/"), !_files.contains(where: { $0.name == name }) else {
			_action.failure = .localized("That name is taken or has a slash in it.")
			return
		}
		let (old, new, source) = (_path(file.name), _path(name), self.source)
		_action.run(file.name) {
			try await DevTunnelRunner.perform { try $0.files(of: source).rename(from: old, to: new) }
			try await _fetch()
			return nil
		}
	}
}

extension DeviceFilesView where Header == EmptyView {
	init(title: String, source: DevFileSource, path: String? = nil) {
		self.init(title: title, source: source, path: path) { EmptyView() }
	}
}

#endif
