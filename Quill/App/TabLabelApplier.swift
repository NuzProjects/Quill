import SwiftUI
import UIKit

struct TabLabelApplier: UIViewControllerRepresentable {
	let tabs: [TabEnum]
	let showLabels: Bool
	func makeUIViewController(context: Context) -> Applier { Applier() }
	func updateUIViewController(_ controller: Applier, context: Context) {
		controller.tabs = tabs
		controller.showLabels = showLabels
		controller.apply()
		DispatchQueue.main.async { controller.apply() }
	}
	final class Applier: UIViewController {
		var tabs: [TabEnum] = []
		var showLabels = true
		private var appliedLabels: Bool?
		override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); apply() }
		func apply() {
			guard let window = view.window, let bar = window.firstTabBar, let items = bar.items, items.count == tabs.count else { return }
			let showLabels = showLabels
			let update = {
				for (item, tab) in zip(items, self.tabs) {
					item.title = showLabels ? tab.title : nil
					item.accessibilityLabel = tab.title
					item.imageInsets = showLabels ? .zero : UIEdgeInsets(top: 6, left: 0, bottom: -6, right: 0)
				}
				bar.setNeedsLayout()
				bar.layoutIfNeeded()
			}
			if let appliedLabels, appliedLabels != showLabels, !UIAccessibility.isReduceMotionEnabled {
				UIView.transition(with: bar, duration: 0.32, options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState], animations: update)
			} else {
				update()
			}
			appliedLabels = showLabels
		}
	}
}

private extension UIView {
	var firstTabBar: UITabBar? {
		if let bar = self as? UITabBar { return bar }
		for sub in subviews { if let bar = sub.firstTabBar { return bar } }
		return nil
	}
}
