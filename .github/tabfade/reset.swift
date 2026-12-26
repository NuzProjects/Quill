import UIKit

/// Puts a tab you are leaving back at the top of its first page, without rebuilding it.
enum TabReset {
	@MainActor static func toTop(_ controller: UIViewController) {
		guard let navigation = navigation(in: controller) else { return }
		if navigation.viewControllers.count > 1 {
			navigation.popToRootViewController(animated: false)
			navigation.view.layoutIfNeeded()
		}
		guard let root = navigation.viewControllers.first else { return }
		root.navigationItem.searchController?.isActive = false
		scrollToTop(root.view)
		navigation.navigationBar.sizeToFit()
		navigation.view.layoutIfNeeded()
		// The bar grows back to its large title above, which moves the top.
		scrollToTop(root.view)
	}

	@MainActor private static func navigation(in controller: UIViewController) -> UINavigationController? {
		if let navigation = controller as? UINavigationController { return navigation }
		return controller.children.lazy.compactMap { navigation(in: $0) }.first
	}

	@MainActor private static func scrollToTop(_ view: UIView) {
		if let scroll = view as? UIScrollView {
			let top = -scroll.adjustedContentInset.top
			if scroll.contentOffset.y > top {
				scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: top), animated: false)
			}
		}
		view.subviews.forEach(scrollToTop)
	}
}
