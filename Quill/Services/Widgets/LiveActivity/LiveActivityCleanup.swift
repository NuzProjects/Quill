#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit
#endif

/// Live Activities were removed in 1.4.1. This ends any that an older version left on screen.
enum LiveActivityCleanup {
	static func endLeftovers() {
		#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
		guard #available(iOS 16.2, *) else { return }
		for stale in Activity<QuillProgressAttributes>.activities {
			Task { await stale.end(nil, dismissalPolicy: .immediate) }
		}
		#endif
	}
}
