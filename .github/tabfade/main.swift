import SwiftUI
import UIKit

// Temporary repro: switch tabs quickly and record what the top bar does.
let mode = ProcessInfo.processInfo.environment["MODE"] ?? "current"

extension UIView {
	var firstTabBar: UITabBar? {
		if let bar = self as? UITabBar { return bar }
		for sub in subviews { if let bar = sub.firstTabBar { return bar } }
		return nil
	}
}

@MainActor func crossfade() {
	guard mode != "nofade",
		  let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow),
		  let bar = window.firstTabBar else { return }
	var responder: UIResponder? = bar
	while let current = responder, !(current is UITabBarController) { responder = current.next }
	guard let page = (responder as? UITabBarController)?.selectedViewController?.view,
		  let container = bar.superview,
		  let snapshot = page.snapshotView(afterScreenUpdates: false) else { return }
	snapshot.frame = page.convert(page.bounds, to: container)
	snapshot.isUserInteractionEnabled = false
	container.insertSubview(snapshot, belowSubview: bar)
	UIView.animate(withDuration: 0.28, delay: 0.04, options: [.curveEaseInOut, .allowUserInteraction]) {
		snapshot.alpha = 0
	} completion: { _ in snapshot.removeFromSuperview() }
}

struct Page: View {
	let title: String
	var body: some View {
		NavigationStack {
			List(0..<20) { Text("\(title) row \($0)") }
				.listStyle(.plain)
				.searchable(text: .constant(""), placement: .navigationBarDrawer(displayMode: .always))
				.toolbar {
					if title != "Settings" {
					ToolbarItem(placement: .topBarLeading) { Button("Edit") {} }
					ToolbarItemGroup(placement: .topBarTrailing) {
						Button {} label: { Image(systemName: "line.3.horizontal.decrease") }
						Button {} label: { Image(systemName: "plus") }
					}
					}
				}
				.navigationTitle(title)
				.navigationBarTitleDisplayMode(title == "Library" ? .inline : .large)
				.scrollEdgeEffectStyle(.soft, for: .top)
				.toolbarBackgroundVisibility(.hidden, for: .navigationBar)
		}
	}
}

struct Root: View {
	@State private var selected = 1
	@State private var previous = 1
	@State private var resets: [Int: Int] = [:]
	func go(_ tab: Int) {
		crossfade()
		if mode == "noanim" {
			UIView.setAnimationsEnabled(false)
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { UIView.setAnimationsEnabled(true) }
		}
		selected = tab
	}
	var body: some View {
		TabView(selection: Binding(get: { selected }, set: { go($0) })) {
			ForEach([0, 1, 2], id: \.self) { tab in
				Page(title: ["Sources", "Library", "Settings"][tab])
					.id(resets[tab] ?? 0)
					.transaction { if mode == "txn" { $0.animation = nil; $0.disablesAnimations = true } }
					.tabItem { Label(["Sources", "Library", "Settings"][tab], systemImage: ["globe.desk", "square.grid.2x2", "gearshape.2"][tab]) }
					.tag(tab)
			}
		}
		.onChange(of: selected) { new in
			if mode != "noreset", previous != new { resets[previous, default: 0] += 1 }
			previous = new
		}
		.preferredColorScheme(.dark)
		.task {
			func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
			await wait(16)
			for _ in 0..<3 { go(2); await wait(1.5); go(1); await wait(1.5) }
		}
	}
}

struct ReproApp: App { var body: some Scene { WindowGroup { Root() } } }
ReproApp.main()
