/// Lets a progress value through only when it has moved enough to be seen.
struct ProgressThrottle {
	var step = 0.01
	private var last: Double?

	mutating func shouldReport(_ progress: Double) -> Bool {
		if let last, progress < 1, progress >= last, progress - last < step { return false }
		last = progress
		return true
	}
}
