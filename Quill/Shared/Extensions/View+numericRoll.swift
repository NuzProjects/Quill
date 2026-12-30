import SwiftUI

extension View {
	/// Kept for call-site compatibility; renders numbers immediately without rolling transitions.
	func numericRoll(_ value: Double) -> some View {
		self
	}

	func numericRoll<V: BinaryInteger>(_ value: V) -> some View {
		self
	}

	/// Kept for call-site compatibility; renders numbers immediately without animating on appear.
	func animatedNumber<V: BinaryInteger>(_ value: V) -> some View {
		self
	}
}
