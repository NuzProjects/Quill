import SwiftUI
import NimbleViews
import NimbleExtensions

/// The dylibs and frameworks inside an app, to save or share.
struct ExportLibrariesView: View {
	var app: AppInfoPresentable

	private struct Library: Identifiable {
		let url: URL
		let path: String
		var id: String { path }
	}

	@State private var _libraries: [Library]?

	var body: some View {
		NBList(.localized("Export Libraries")) {
			if let libraries = _libraries {
				if libraries.isEmpty {
					Text(.localized("This app has no dylibs or frameworks."))
						.font(.footnote)
						.foregroundColor(.disabled())
				} else {
					Section {
						ForEach(libraries) { library in
							Button {
								UIActivityViewController.show(activityItems: [library.url])
							} label: {
								Text(library.path)
									.foregroundStyle(.primary)
							}
							.accessibilityHint(String.localized("Shares this file"))
						}
					} footer: {
						Text(.localized("Tap one to save or share it. Code from an App Store app that is still encrypted won't work elsewhere."))
					}
					Section {
						Button(.localized("Export All"), systemImage: "square.and.arrow.up") {
							UIActivityViewController.show(activityItems: libraries.map(\.url))
						}
					}
				}
			} else {
				ProgressView()
			}
		}
		.task {
			guard _libraries == nil, let directory = Storage.shared.getAppDirectory(for: app) else {
				_libraries = _libraries ?? []
				return
			}
			_libraries = await Task.detached(priority: .userInitiated) { Self._find(in: directory) }.value
		}
	}

	private nonisolated static func _find(in app: URL) -> [Library] {
		guard let paths = FileManager.default.enumerator(atPath: app.path) else { return [] }
		var result: [Library] = []
		while let path = paths.nextObject() as? String {
			switch (path as NSString).pathExtension.lowercased() {
			case "framework":
				// Taken whole.
				paths.skipDescendants()
				result.append(Library(url: app.appendingPathComponent(path), path: path))
			case "dylib":
				result.append(Library(url: app.appendingPathComponent(path), path: path))
			default:
				continue
			}
		}
		return result.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
	}
}
