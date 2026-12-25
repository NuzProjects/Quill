import SwiftUI
import UIKit

// Temporary repro of the tab switch fade, slowed down so a screenshot lands in the middle of it.
let mode = ProcessInfo.processInfo.environment["MODE"] ?? "old"

extension UIView {
	var firstTabBar: UITabBar? {
		if let bar = self as? UITabBar { return bar }
		for sub in subviews { if let bar = sub.firstTabBar { return bar } }
		return nil
	}
}

@MainActor func crossfade() {
	guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow),
		  let bar = window.firstTabBar else { return }
	let snapshot: UIView
	if mode == "old" {
		let barFrame = bar.convert(bar.bounds, to: window)
		let barAtBottom = !bar.isHidden && barFrame.minY > window.bounds.midY
		let frame = barAtBottom ? CGRect(x: 0, y: 0, width: window.bounds.width, height: barFrame.minY) : window.bounds
		print("bar", barFrame, "window", window.bounds)
		guard let s = window.resizableSnapshotView(from: frame, afterScreenUpdates: false, withCapInsets: .zero) else { return }
		window.addSubview(s)
		snapshot = s
	} else {
		var responder: UIResponder? = bar
		while let next = responder, !(next is UITabBarController) { responder = next.next }
		guard let controller = responder as? UITabBarController,
			  let page = controller.selectedViewController?.view,
			  let container = bar.superview,
			  let s = page.snapshotView(afterScreenUpdates: false) else { print("no controller"); return }
		s.frame = page.convert(page.bounds, to: container)
		container.insertSubview(s, belowSubview: bar)
		print("container", type(of: container), "page", s.frame)
		snapshot = s
	}
	UIView.animate(withDuration: 12, delay: 0, options: [.curveLinear, .allowUserInteraction]) {
		snapshot.alpha = 0
	} completion: { _ in snapshot.removeFromSuperview() }
}

struct Root: View {
	@State private var selected = 2
	var body: some View {
		TabView(selection: $selected) {
			NavigationStack {
				Text("No Repositories").navigationTitle("Sources")
					.toolbar { ToolbarItem { Button("Add") {} } }
			}
			.tabItem { Label("Sources", systemImage: "globe.desk") }.tag(0)
			NavigationStack { Text("Library").navigationTitle("Library") }
				.tabItem { Label("Library", systemImage: "square.grid.2x2") }.tag(1)
			NavigationStack {
				List(0..<30) { Label("Settings row \($0)", systemImage: "gear") }
					.navigationTitle("Settings")
			}
			.tabItem { Label("Settings", systemImage: "gearshape.2") }.tag(2)
		}
		.preferredColorScheme(.dark)
		.task {
			try? await Task.sleep(nanoseconds: 4_000_000_000)
			crossfade()
			selected = 0
		}
	}
}

struct ReproApp: App { var body: some Scene { WindowGroup { Root() } } }
ReproApp.main()
