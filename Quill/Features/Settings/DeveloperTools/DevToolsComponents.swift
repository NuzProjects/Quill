#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import SwiftUI
import NimbleViews
import NimbleExtensions

/// What a button on a tool's screen is doing. One thing at a time per screen.
@MainActor
final class DevToolAction: ObservableObject {
	@Published private(set) var running: String?
	@Published private(set) var message: String?
	@Published var failure: String?

	var isBusy: Bool { running != nil }

	/// The work returns what to tell the person when it's done, or nil if they can see it.
	func run(_ id: String, _ work: @escaping @MainActor () async throws -> String?) {
		guard running == nil else { return }
		running = id
		message = nil
		Task {
			defer { running = nil }
			do {
				message = try await work()
			} catch is CancellationError {
			} catch JITError.pairingRefused {
				// This explains itself and offers to fix it.
				PairingHealth.offer()
			} catch {
				DevLog.shared.error(error, while: "Developer Tools: \(id)", category: "Device")
				failure = error.localizedDescription
			}
		}
	}
}

/// Loads what a screen shows.
@MainActor
final class DevToolLoader: ObservableObject {
	@Published private(set) var isLoading = false
	@Published private(set) var error: String?

	private var _task: Task<Void, Never>?

	/// Joins a load that's already going. It has its own task, because SwiftUI cancels the one
	/// behind pull to refresh whenever the list changes.
	func load(_ work: @escaping @MainActor () async throws -> Void) async {
		if let _task { return await _task.value }
		let task = Task {
			isLoading = true
			defer { isLoading = false }
			do {
				try await work()
				error = nil
			} catch is CancellationError {
			} catch {
				DevLog.shared.error(error, while: "Loading a developer tool", category: "Device")
				self.error = error.localizedDescription
			}
		}
		_task = task
		await task.value
		_task = nil
	}
}

/// A row that runs something, with a spinner while it does.
struct DevToolButton: View {
	let title: String
	let systemImage: String
	var role: ButtonRole?
	let id: String
	@ObservedObject var action: DevToolAction
	let perform: () -> Void

	init(
		_ title: String, systemImage: String, role: ButtonRole? = nil,
		id: String, action: DevToolAction, perform: @escaping () -> Void
	) {
		self.title = title
		self.systemImage = systemImage
		self.role = role
		self.id = id
		self.action = action
		self.perform = perform
	}

	var body: some View {
		Button(role: role, action: perform) {
			HStack {
				Label(title, systemImage: systemImage)
				if action.running == id {
					Spacer()
					ProgressView()
				}
			}
		}
		.disabled(action.isBusy)
	}
}

/// Shown instead of a tool's content until there is some: loading, what went wrong, or nothing there.
struct DevToolPlaceholder: View {
	@ObservedObject var loader: DevToolLoader
	let emptyTitle: String
	let emptyImage: String
	let emptyMessage: String
	let retry: () async -> Void

	var body: some View {
		Section {
			if let error = loader.error, !loader.isLoading {
				QuillEmptyState(title: .localized("Couldn't Load"), systemImage: "exclamationmark.triangle", message: error) {
					Button(.localized("Try Again")) { Task { await retry() } }
				}
			} else if loader.isLoading {
				ProgressView().frame(maxWidth: .infinity)
			} else {
				QuillEmptyState(title: emptyTitle, systemImage: emptyImage, message: emptyMessage) { EmptyView() }
			}
		}
	}
}

/// A small line under the content: what just happened, or why it couldn't be updated.
struct DevToolNote: View {
	let text: String?

	var body: some View {
		if let text {
			Section {
				Text(text)
					.font(.footnote)
					.foregroundStyle(.secondary)
			}
		}
	}
}

extension View {
	func devToolFailure(_ action: DevToolAction) -> some View {
		modifier(_DevToolFailure(action: action))
	}

	/// For IDs, flags and filters.
	func devToolInput() -> some View {
		textInputAutocapitalization(.never).autocorrectionDisabled()
	}
}

private struct _DevToolFailure: ViewModifier {
	@ObservedObject var action: DevToolAction

	func body(content: Content) -> some View {
		content.alert(
			.localized("Something Went Wrong"),
			isPresented: Binding(get: { action.failure != nil }, set: { if !$0 { action.failure = nil } }),
			presenting: action.failure
		) { _ in
			Button(.localized("OK"), role: .cancel) {}
		} message: { failure in
			Text(failure)
		}
	}
}

#endif
