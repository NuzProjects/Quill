import SwiftUI
import UIKit

// Temporary: the tab fade with real taps, slowed down.
let env = ProcessInfo.processInfo.environment
let mode = env["MODE"] ?? "page"
let duration = 8.0

func note(_ text: String) {
	guard let path = env["LOG"] else { return }
	let line = text + "\n"
	if let handle = FileHandle(forWritingAtPath: path) {
		handle.seekToEndOfFile(); handle.write(Data(line.utf8)); try? handle.close()
	} else {
		try? line.write(toFile: path, atomically: false, encoding: .utf8)
	}
}

extension UIView {
	var firstTabBar: UITabBar? {
		if let bar = self as? UITabBar { return bar }
		for sub in subviews { if let bar = sub.firstTabBar { return bar } }
		return nil
	}
}

@MainActor func crossfade(from old: Int, to new: Int) {
	guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow),
		  let bar = window.firstTabBar else { return }
	var responder: UIResponder? = bar
	while let current = responder, !(current is UITabBarController) { responder = current.next }
	guard let controller = responder as? UITabBarController, let page = controller.selectedViewController?.view else { return }
	note("SWITCH \(mode) from=\(old) to=\(new) uikitAlreadyShows=\(controller.selectedIndex)")
	switch mode {
	case "page": // what Quill 1.4.3 Beta 5 and 6 do
		guard let container = bar.superview, let snapshot = page.snapshotView(afterScreenUpdates: false) else { return }
		snapshot.frame = page.convert(page.bounds, to: container)
		container.insertSubview(snapshot, belowSubview: bar)
		UIView.animate(withDuration: duration, delay: 0, options: [.curveLinear, .allowUserInteraction]) { snapshot.alpha = 0 } completion: { _ in snapshot.removeFromSuperview() }
	case "layer": // a fade of the layer that holds the pages, with no picture of our own
		let transition = CATransition()
		transition.type = .fade
		transition.duration = duration
		transition.timingFunction = CAMediaTimingFunction(name: .linear)
		let holder = page.superview ?? page
		note("HOLDER \(type(of: holder)) containsBar=\(bar.isDescendant(of: holder))")
		holder.layer.add(transition, forKey: "tabFade")
	default:
		break
	}
}

struct Page: View {
	let title: String
	var body: some View {
		NavigationStack {
			List(0..<20) { Text("\(title) row \($0)") }
				.searchable(text: .constant(""), placement: .automatic)
				.navigationTitle(title)
				.navigationBarTitleDisplayMode(title == "Library" ? .inline : .large)
				.toolbar {
					if title != "Settings" {
						ToolbarItem(placement: .topBarLeading) { Button("Edit") {} }
						ToolbarItemGroup(placement: .topBarTrailing) {
							Button {} label: { Image(systemName: "line.3.horizontal.decrease") }
							Button {} label: { Image(systemName: "plus") }
						}
					}
				}
				.scrollEdgeEffectStyle(.soft, for: .top)
				.toolbarBackgroundVisibility(.hidden, for: .navigationBar)
		}
	}
}

struct Root: View {
	@State private var selected = 1
	var body: some View {
		TabView(selection: Binding(get: { selected }, set: { new in
			if new != selected { crossfade(from: selected, to: new) }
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
ReproApp.main()
