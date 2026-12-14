import SwiftUI

/// Identifies the signing, importing or downloading job the popup is showing.
struct ProgressPopupItem: Identifiable {
	let id: String
}

extension View {
	/// Shows the install-style popup while an app is being signed, imported or downloaded.
	func progressPopup() -> some View { modifier(ProgressPopupModifier()) }
}

private struct ProgressPopupModifier: ViewModifier {
	@ObservedObject private var signing = SigningProgress.shared
	@ObservedObject private var imports = ImportProgress.shared
	@ObservedObject private var downloads = DownloadManager.shared
	@State private var item: ProgressPopupItem?

	private var currentID: String? {
		signing.visibleJobs.first?.id.uuidString
			?? downloads.downloads.first?.id
			?? imports.jobs.first(where: { !$0.isUpdate })?.id.uuidString
	}

	func body(content: Content) -> some View {
		content
			.onChange(of: currentID) { id in
				item = id.map(ProgressPopupItem.init)
			}
			.sheet(item: $item) { item in
				ProgressPopupView(id: item.id)
					.presentationDetents([.height(200)])
					.presentationDragIndicator(.visible)
			}
	}
}

private struct ProgressPopupView: View {
	let id: String
	@ObservedObject private var signing = SigningProgress.shared
	@ObservedObject private var imports = ImportProgress.shared
	@ObservedObject private var downloads = DownloadManager.shared
	@State private var failure: SigningFailure?

	var body: some View {
		let state = _state()
		ZStack {
			ProgressPanelIcon(image: state.icon, url: state.iconURL, progress: state.failed ? nil : state.fraction, size: 54)
			Label(state.title, systemImage: state.symbol)
				.padding()
				.labelStyle(.titleAndIcon)
				.foregroundStyle(state.failed ? Color.red : Color.primary)
				.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
				.animation(.smooth, value: state.symbol)
			if let action = state.action {
				Button(action.title, role: action.destructive ? .destructive : nil, action: action.run)
					.padding()
					.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
		.background(Color(UIColor.secondarySystemBackground))
		.clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
		.padding()
		.sheet(item: $failure) { SigningFailureView(failure: $0) }
	}

	private struct PopupState {
		var name = ""
		var icon: UIImage?
		var iconURL: URL?
		var fraction = 0.0
		var title = ""
		var symbol = "arrow.down.circle"
		var failed = false
		var action: (title: String, destructive: Bool, run: () -> Void)?
	}

	private func _state() -> PopupState {
		var state = PopupState()
		if let job = signing.jobs.first(where: { $0.id.uuidString == id }) {
			state.name = job.name
			state.icon = job.icon
			state.fraction = job.stage.fraction
			state.title = job.stage == .failed ? (job.failureReason ?? job.stage.title) : job.stage.title
			state.failed = job.stage == .failed
			state.symbol = job.stage == .complete ? "checkmark.circle" : job.stage == .failed ? "exclamationmark.triangle" : "signature"
			if job.stage.isActive {
				state.action = (String.localized("Cancel"), true, { signing.cancel(job.id) })
			} else if job.stage == .failed {
				state.action = (String.localized("Details"), false, {
					failure = SigningFailure(appName: job.name, icon: job.icon, error: job.failureDetail ?? job.failureReason ?? job.stage.title)
				})
			}
		} else if let download = downloads.downloads.first(where: { $0.id == id }) {
			state.name = download.displayName ?? download.fileName
			state.icon = download.appIcon
			state.iconURL = download.iconURL
			state.fraction = download.overallProgress
			state.title = String.localized("Downloading") + " " + state.name
			state.action = (String.localized("Cancel"), true, { DownloadManager.shared.cancelDownload(download) })
		} else if let job = imports.jobs.first(where: { $0.id.uuidString == id }) {
			state.name = job.name
			state.icon = job.icon
			state.fraction = job.fraction
			state.title = String.localized("Importing") + " " + job.name
			state.symbol = "square.and.arrow.down"
		} else {
			state.fraction = 1
			state.title = String.localized("Done")
			state.symbol = "checkmark.circle"
		}
		return state
	}
}
