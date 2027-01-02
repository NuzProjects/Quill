import SwiftUI

extension View {
	/// Liquid Glass on iOS 26, a blurred capsule with a soft shadow before that.
	@ViewBuilder
	func glassCapsule(interactive: Bool = false) -> some View {
		if #available(iOS 26, *) {
			glassEffect(.regular.interactive(interactive), in: Capsule())
		} else {
			background(.regularMaterial, in: Capsule())
				.overlay(Capsule().stroke(Color.primary.opacity(0.08)))
				.shadow(color: .black.opacity(0.08), radius: 8, y: 3)
		}
	}
}
