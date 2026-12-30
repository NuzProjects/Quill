import SwiftUI

/// Displays text with monospaced digits immediately (no rolling/count-up animation on appear).
public struct NBRollingText: View {
	public var text: String

	public init(_ text: String) {
		self.text = text
	}

	public var body: some View {
		Text(verbatim: text)
			.monospacedDigit()
	}
}
