import SwiftUI
import UIKit

// Temporary: does resetting a tab in place put it back at the top of its first page?
extension UIView {
	var firstTabBar: UITabBar? {
		if let bar = self as? UITabBar { return bar }
		for sub in subviews { if let bar = sub.firstTabBar { return bar } }
		return nil
	}
	var scrolls: [UIScrollView] { (self as? UIScrollView).map { [$0] } ?? subviews.flatMap(\.scrolls) }
}

@MainActor func tabController() -> UITabBarController? {
	let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow)
	var responder: UIResponder? = window?.firstTabBar
	while let current = responder, !(current is UITabBarController) { responder = current.next }
	return responder as? UITabBarController
}

final class Flags: ObservableObject {
	static let shared = Flags()
	@Published var updates = false
}

struct Page: View {
	let title: String
	@ObservedObject var flags = Flags.shared
	var body: some View {
		NavigationStack {
			List(0..<40) { Text("\(title) row \($0)") }
				.navigationDestination(isPresented: title == "Settings" ? $flags.updates : .constant(false)) {
					Text("Pushed page").navigationTitle("Updates")
				}
				.searchable(text: .constant(""), placement: title == "Sources" ? .navigationBarDrawer(displayMode: .always) : .automatic)
				.navigationTitle(title)
				.navigationBarTitleDisplayMode(title == "Library" ? .inline : .large)
				.toolbar {
					if title != "Settings" {
						ToolbarItem(placement: .topBarLeading) { Button("Edit") {} }
					}
				}
				.scrollEdgeEffectStyle(.soft, for: .top)
				.toolbarBackgroundVisibility(.hidden, for: .navigationBar)
		}
	}
}

struct Root: View {
	@State private var selected = 2
	func go(_ tab: Int) {
		if let controller = tabController()?.selectedViewController { TabReset.toTop(controller) }
		selected = tab
	}
	func log(_ step: String) {
		let page = tabController()?.selectedViewController
		let offsets = page?.view.scrolls.map { "\(Int($0.contentOffset.y))/\(Int(-$0.adjustedContentInset.top))" } ?? []
		print("STEP", step, "updates=\(Flags.shared.updates)", offsets)
		fflush(stdout)
	}
	func scrollDown() {
		for scroll in tabController()?.selectedViewController?.view.scrolls ?? [] {
			scroll.setContentOffset(CGPoint(x: 0, y: 500), animated: false)
		}
	}
	var body: some View {
		TabView(selection: $selected) {
			ForEach([0, 1, 2], id: \.self) { tab in
				Page(title: ["Sources", "Library", "Settings"][tab])
					.tabItem { Label(["Sources", "Library", "Settings"][tab], systemImage: ["globe.desk", "square.grid.2x2", "gearshape.2"][tab]) }
					.tag(tab)
			}
		}
		.preferredColorScheme(.dark)
		.task {
			func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
			// Each step holds for 8 seconds, so the script can take its picture.
			await wait(8); log("a-settings-fresh")
			await wait(8); scrollDown(); await wait(2); log("b-settings-scrolled")
			await wait(8); go(1); await wait(1); go(2); await wait(2); log("c-settings-back")
			await wait(8); Flags.shared.updates = true; await wait(2); log("d-pushed")
			await wait(8); go(1); await wait(1); go(2); await wait(2); log("e-back-at-root")
			await wait(8); Flags.shared.updates = true; await wait(2); log("f-push-again")
			await wait(8); go(0); await wait(2); scrollDown(); await wait(2); log("g-sources-scrolled")
			await wait(8); go(1); await wait(1); go(0); await wait(2); log("h-sources-back")
			await wait(8); go(1); await wait(2); scrollDown(); await wait(1); go(0); await wait(1); go(1); await wait(2); log("i-library-back")
		}
	}
}

struct ReproApp: App { var body: some Scene { WindowGroup { Root() } } }
ReproApp.main()
