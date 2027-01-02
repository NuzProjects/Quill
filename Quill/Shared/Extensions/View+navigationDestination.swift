import SwiftUI

extension View {
	@ViewBuilder
	func navigationDestinationIfAvailable<Item: Identifiable & Hashable, Destination: View>(
		item: Binding<Item?>,
		@ViewBuilder destination: @escaping (Item) -> Destination
	) -> some View {
		if #available(iOS 17, *) {
			self.navigationDestination(item: item, destination: destination)
		} else {
			self.navigationDestination(
				isPresented: Binding(
					get: { item.wrappedValue != nil },
					set: { if !$0 { item.wrappedValue = nil } }
				)
			) {
				if let value = item.wrappedValue {
					destination(value)
				}
			}
		}
	}
}
