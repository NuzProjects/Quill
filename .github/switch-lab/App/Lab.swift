import SwiftUI
import UIKit

enum JITAvailability { static let isSupported = true }
extension String { static func localized(_ key: String) -> String { key } }

let variant = ProcessInfo.processInfo.environment["VARIANT"] ?? "new"

@main
struct LabApp: App {
	var body: some Scene {
		WindowGroup {
			TabView(selection: .constant(1)) {
				Color.black.tabItem { Label("Sources", systemImage: "globe") }.tag(0)
				LabLibrary().tabItem { Label("Library", systemImage: "square.grid.2x2") }.tag(1)
				Color.black.tabItem { Label("Settings", systemImage: "gearshape") }.tag(2)
			}
			.preferredColorScheme(.dark)
			.onAppear { Tracer.shared.start() }
		}
	}
}

struct LabLibrary: View {
	@State private var section = LibrarySection.library
	@State private var search = ""

	var body: some View {
		NBNavigationView("Library") {
			content
				.searchable(text: $search, placement: .platform())
				.refreshable { try? await Task.sleep(nanoseconds: 700_000_000) }
				.toolbar {
					ToolbarItem(placement: .topBarLeading) { Button("Edit") {} }
					ToolbarItemGroup(placement: .topBarTrailing) { Button("Add", systemImage: "plus") {} }
				}
		}
	}

	@ViewBuilder
	private var content: some View {
		switch variant {
		case "old":
			ZStack {
				NBListAdaptable { rows }
			}
			.modifier(LibrarySectionBar(selection: $section))
		case "newgrid":
			ZStack {
				ScrollView {
					LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
						Section {
							VStack(alignment: .leading, spacing: 24) {
								ForEach(0..<8, id: \.self) { i in
									RoundedRectangle(cornerRadius: 16).fill(.blue).frame(height: 90).overlay(Text("Grid \(i)"))
								}
							}
							.padding(.horizontal)
						} header: {
							LibrarySectionHeader(selection: $section)
						}
					}
					.padding(.bottom, 24)
				}
			}
			.modifier(LibraryScrollWatcher())
		default:
			ZStack {
				NBListAdaptable {
					Section { rows } header: { LibrarySectionHeader(selection: $section) }
				}
				.environment(\.nbFlatSections, true)
			}
			.modifier(LibraryScrollWatcher())
		}
	}

	@ViewBuilder
	private var rows: some View {
		NBSection("Signed", secondary: "3") {
			ForEach(0..<3, id: \.self) { row($0, color: .green).nbRowSeparators(index: $0, count: 3) }
		}
		NBSection("Imported", secondary: "3") {
			ForEach(3..<6, id: \.self) { row($0, color: .orange).nbRowSeparators(index: $0 - 3, count: 3) }
		}
	}

	private func row(_ i: Int, color: Color) -> some View {
		HStack(spacing: 14) {
			RoundedRectangle(cornerRadius: 13).fill(color).frame(width: 56, height: 56)
			VStack(alignment: .leading) {
				Text("App \(i)")
				Text("1.0 • dev.example.app\(i)").font(.footnote).foregroundStyle(.secondary)
			}
			Spacer()
		}
		.padding(.vertical, 4)
	}
}

/// Writes where the switch, the search field and the list are, once per screen frame.
final class Tracer: NSObject {
	static let shared = Tracer()
	private var link: CADisplayLink?
	private var file: FileHandle?

	func start() {
		guard link == nil else { return }
		let path = "/tmp/lab/trace-\(variant).csv"
		FileManager.default.createFile(atPath: path, contents: nil)
		file = FileHandle(forWritingAtPath: path)
		link = CADisplayLink(target: self, selector: #selector(tick))
		link?.add(to: .main, forMode: .common)
	}

	private func find<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
		if let match = view as? T, !match.isHidden, match.window != nil { return match }
		for child in view.subviews {
			if let match = find(type, in: child) { return match }
		}
		return nil
	}

	private func y(_ view: UIView?) -> String {
		guard let view else { return "" }
		let layer = view.layer.presentation() ?? view.layer
		let target = view.window!.layer.presentation() ?? view.window!.layer
		return String(format: "%.1f", layer.convert(layer.bounds, to: target).minY)
	}

	@objc private func tick() {
		guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
		let scroll = find(UIScrollView.self, in: window)
		let line = [
			String(format: "%.3f", CACurrentMediaTime()),
			y(find(UISegmentedControl.self, in: window)),
			y(find(UISearchBar.self, in: window)),
			scroll.map { String(format: "%.1f", $0.contentOffset.y) } ?? "",
			scroll.map { String(format: "%.1f", $0.adjustedContentInset.top) } ?? "",
		].joined(separator: ",")
		file?.write(Data((line + "\n").utf8))
	}
}
