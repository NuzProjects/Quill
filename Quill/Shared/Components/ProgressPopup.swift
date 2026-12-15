import SwiftUI
import NukeUI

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
	@ObservedObject private var updater = QuillUpdater.shared
	@State private var item: ProgressPopupItem?

	private var currentID: String? {
		QuillUpdateProgress.state(updater: updater, signing: signing, imports: imports) != nil ? QuillUpdateProgress.id
			: signing.visibleJobs.first?.id.uuidString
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
	@ObservedObject private var updater = QuillUpdater.shared
	@State private var failure: SigningFailure?
	@State private var quillIcon: UIImage?

	var body: some View {
		let state = _state()
		ZStack {
			ProgressPopupIcon(image: state.icon, url: state.iconURL, progress: state.failed ? nil : state.fraction)
			Label(state.title, systemImage: state.symbol)
				.padding()
				.labelStyle(.titleAndIcon)
				.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
				.animation(.smooth, value: state.symbol)
			if let action = state.action {
				Button(action.title, action: action.run)
					.padding()
					.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
		.background(Color(UIColor.secondarySystemBackground))
		.clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
		.padding()
		.sheet(item: $failure) { SigningFailureView(failure: $0) }
		.task {
			guard id == QuillUpdateProgress.id else { return }
			quillIcon = await Task.detached { iconTest(Bundle.main.bundleURL) }.value
		}
	}

	private struct PopupState {
		var name = ""
		var icon: UIImage?
		var iconURL: URL?
		var fraction = 0.0
		var title = ""
		var symbol = "arrow.down.circle"
		var failed = false
		var action: (title: String, run: () -> Void)?
	}

	private func _state() -> PopupState {
		var state = PopupState()
		if id == QuillUpdateProgress.id {
			let update = QuillUpdateProgress.state(updater: updater, signing: signing, imports: imports)
			state.icon = quillIcon
			state.fraction = update?.fraction ?? 1
			state.title = update?.title ?? String.localized("Done")
			state.symbol = "arrow.down.circle"
		} else if let job = signing.jobs.first(where: { $0.id.uuidString == id }) {
			state.name = job.name
			state.icon = job.icon
			state.fraction = job.stage.fraction
			state.title = job.stage == .failed ? (job.failureReason ?? job.stage.title) : job.stage.title
			state.failed = job.stage == .failed
			state.symbol = job.stage == .complete ? "checkmark.circle" : job.stage == .failed ? "exclamationmark.triangle" : "signature"
			if job.stage == .failed {
				state.action = (String.localized("Details"), {
					failure = SigningFailure(appName: job.name, icon: job.icon, error: job.failureDetail ?? job.failureReason ?? job.stage.title)
				})
			}
		} else if let download = downloads.downloads.first(where: { $0.id == id }) {
			state.name = download.displayName ?? download.fileName
			state.icon = download.appIcon
			state.iconURL = download.iconURL
			state.fraction = download.overallProgress
			state.title = String.localized("Downloading")
		} else if let job = imports.jobs.first(where: { $0.id.uuidString == id }) {
			state.name = job.name
			state.icon = job.icon
			state.fraction = job.fraction
			state.title = String.localized("Importing")
			state.symbol = "square.and.arrow.down"
		} else {
			state.fraction = 1
			state.title = String.localized("Done")
			state.symbol = "checkmark.circle"
		}
		return state
	}
}

/// Progress of Quill updating or reinstalling itself, shown in the same popup as other apps.
enum QuillUpdateProgress {
	static let id = "quill-update"

	@MainActor
	static func state(updater: QuillUpdater, signing: SigningProgress, imports: ImportProgress) -> (title: String, fraction: Double)? {
		if updater.signedUpdate != nil {
			return (updater.installLabel ?? String.localized("Installing"), 0.7 + updater.installFraction * 0.3)
		}
		switch updater.phase {
		case .downloading:
			if let job = imports.jobs.first(where: \.isUpdate) { return (String.localized("Preparing update"), 0.1 + job.fraction * 0.1) }
			return (String.localized("Downloading update"), 0.05)
		case .signing:
			let stage = signing.jobs.first(where: \.isUpdate)?.stage
			return (stage?.title ?? String.localized("Signing app"), 0.2 + (stage?.fraction ?? 0) * 0.5)
		default:
			return nil
		}
	}
}

/// The app icon the way the install popup draws it: a large icon with a smaller ring that fills in as a pie, and a slow pulse.
private struct ProgressPopupIcon: View {
	let image: UIImage?
	var url: URL?
	var progress: Double?
	@State private var isPulsing = false

	private var done: Bool { (progress ?? 0) >= 1 }

	var body: some View {
		ZStack {
			icon.opacity(0.2)
			if let progress {
				icon
					.frame(width: 54, height: 54)
					.mask(
						ZStack {
							Circle().strokeBorder(Color.white, lineWidth: 4.5)
							InstallProgressView.PieShape(progress: min(1, max(0, progress)))
								.scaleEffect(done ? 2.2 : 1)
								.animation(.smooth, value: done)
						}
					)
					.animation(.smooth, value: progress)
			} else {
				icon
			}
		}
		.scaleEffect(isPulsing ? 0.85 : 0.81)
		.animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: isPulsing)
		.onAppear { isPulsing = true }
	}

	@ViewBuilder
	private var icon: some View {
		if let image {
			Image(uiImage: image).appIconStyle(size: 87)
		} else if let url {
			LazyImage(url: url) { state in
				if let loaded = state.image { loaded.appIconStyle(size: 87) } else { Image("App_Unknown").appIconStyle(size: 87) }
			}
			.frame(width: 87, height: 87)
		} else {
			Image("App_Unknown").appIconStyle(size: 87)
		}
	}
}
