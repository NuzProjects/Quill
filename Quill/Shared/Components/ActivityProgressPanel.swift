import SwiftUI

@MainActor
final class ImportProgress: ObservableObject {
	static let shared = ImportProgress()
	struct Job: Identifiable {
		let id: UUID
		var name: String
		var icon: UIImage?
		var fraction: Double
		var isUpdate = false
	}
	@Published private(set) var jobs: [Job] = []
	func begin(_ name: String) -> UUID {
		let id = UUID(); jobs.append(Job(id: id, name: name, fraction: 0, isUpdate: QuillUpdater.shared.phase == .downloading)); return id
	}
	func update(_ id: UUID?, fraction: Double, name: String? = nil, icon: UIImage? = nil) {
		guard let id, let index = jobs.firstIndex(where: { $0.id == id }) else { return }
		jobs[index].fraction = max(jobs[index].fraction, min(1, max(0, fraction)))
		if let name { jobs[index].name = name }
		if let icon { jobs[index].icon = icon }
	}
	func finish(_ id: UUID?, success: Bool) {
		guard let id else { return }
		if success { update(id, fraction: 1) }
		Task {
			try? await Task.sleep(nanoseconds: success ? 700_000_000 : 0)
			jobs.removeAll { $0.id == id }
		}
	}
}

struct ActivityProgressPanel: View {
	var body: some View {
		VStack(spacing: 8) {
			UpdateProgressPanel()
		}
	}
}

extension AnyTransition {
	static var progressPanel: AnyTransition {
		.asymmetric(
			insertion: .opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)).combined(with: .offset(y: 16)),
			removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)).combined(with: .offset(y: 10))
		)
	}
}
