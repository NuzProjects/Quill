import SwiftUI

public extension View {
	/// Shows list separators only between rows: hides the line above the first row and below the last row.
	func nbRowSeparators(index: Int, count: Int) -> some View {
		self
			.listRowSeparator(index == 0 ? .hidden : .automatic, edges: .top)
			.listRowSeparator(index == count - 1 ? .hidden : .automatic, edges: .bottom)
	}
}
