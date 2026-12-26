import SwiftUI
import UIKit

// Temporary: Quill's own TabReset, taken from TabbarView.swift, driven by real taps.
extension UIView {
	var firstTabBar: UITabBar? {
		if let bar = self as? UITabBar { return bar }
		for sub in subviews { if let bar = sub.firstTabBar { return bar } }
		return nil
	}
}

struct Page: View {
	let title: String
	var body: some View {
		NavigationStack {
			List(0..<40) { row in
				NavigationLink("\(title) row \(row)") { Text("Pushed page").navigationTitle("Pushed") }
			}
			.searchable(text: .constant(""), placement: title == "Sources" ? .navigationBarDrawer(displayMode: .always) : .automatic)
			.navigationTitle(title)
			.navigationBarTitleDisplayMode(title == "Library" ? .inline : .large)
			.toolbar {
				if title != "Settings" {
					ToolbarItem(placement: .topBarLeading) { Button("Edit") {} }
				}
			}
		}
	}
}

struct Root: View {
	@State private var selected = 1
	var body: some View {
		TabView(selection: Binding(get: { selected }, set: { new in
			if new != selected { TabReset.shownPage() }
			selected = new
		})) {
			ForEach([0, 1, 2], id: \.self) { tab in
				Page(title: ["Sources", "Library", "Settings"][tab])
					.tabItem { Label(["Sources", "Library", "Settings"][tab], systemImage: ["globe.desk", "square.grid.2x2", "gearshape.2"][tab]) }
					.tag(tab)
			}
		}
		.preferredColorScheme(.dark)
	}
}

struct ReproApp: App { var body: some Scene { WindowGroup { Root() } } }
