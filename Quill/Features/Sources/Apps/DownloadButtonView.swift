import SwiftUI
import AltSourceKit
import NimbleViews

struct DownloadButtonView: View {
	let sourceURL: URL?
	let source: ASRepository?
	let app: ASRepository.App
	@ObservedObject private var downloadManager = DownloadManager.shared

	var body: some View {
		let currentDownload = downloadManager.getDownload(by: app.currentUniqueId)
		ZStack {
			// Holds the Get button's size, so nothing around it moves when the ring takes its place.
			_getLabel
				.hidden()
				.accessibilityHidden(true)

			if let currentDownload {
				DownloadRingView(download: currentDownload) {
					downloadManager.cancelDownload(currentDownload)
				}
				.compatTransition()
			} else {
				Button {
					if let url = app.currentDownloadUrl {
						let started = downloadManager.startDownload(
							from: url,
							id: app.currentUniqueId,
							sourceProvenance: _sourceProvenance()
						)
						started.iconURL = app.iconURL
					}
				} label: {
					_getLabel
				}
				.buttonStyle(.borderless)
				.compatTransition()
			}
		}
		.animation(.easeInOut(duration: 0.3), value: currentDownload != nil)
	}

	private var _getLabel: some View {
		Text(.localized("Get"))
			.lineLimit(1)
			.font(.headline.weight(.bold))
			.foregroundStyle(Color.white)
			.padding(.horizontal, 28)
			.padding(.vertical, 7)
			.background(Color.accentColor)
			.clipShape(Capsule())
	}

	private func _sourceProvenance() -> SourceAppProvenance? {
		guard let source else { return nil }
		return SourceAppProvenance(sourceURL: sourceURL, repository: source, app: app)
	}
}

/// A spinner until the first bytes arrive, then a progress ring, then a checkmark.
private struct DownloadRingView: View {
	@ObservedObject var download: Download
	let cancel: () -> Void

	var body: some View {
		let progress = min(1, max(0, download.overallProgress))
		let waiting = progress <= 0
		let done = progress >= 0.999

		ZStack {
			Circle()
				.stroke(Color.accentColor.opacity(0.2), lineWidth: 2.3)

			// Driven by the clock: a repeating animation can drift inside list rows.
			TimelineView(.animation(paused: !waiting)) { context in
				Circle()
					.trim(from: 0, to: 0.25)
					.stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
					.rotationEffect(.degrees(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 360))
			}
			.opacity(waiting ? 1 : 0)

			Circle()
				.trim(from: 0, to: progress)
				.stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
				.rotationEffect(.degrees(-90))
				.opacity(waiting ? 0 : 1)

			ZStack {
				if done {
					Image(systemName: "checkmark").compatTransition()
				} else if progress >= 0.75 {
					Image(systemName: "archivebox").compatTransition()
				} else {
					Image(systemName: "square.fill").compatTransition()
				}
			}
			.foregroundStyle(.tint)
			.font(.footnote.bold())
		}
		.frame(width: 31, height: 31)
		.animation(.smooth, value: progress)
		.contentShape(Circle())
		.onTapGesture {
			if progress <= 0.75 { cancel() }
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(progress <= 0.75 ? String.localized("Cancel Download") : String.localized("Downloading"))
		.accessibilityValue("\(Int(progress * 100))%")
		.accessibilityAddTraits(progress <= 0.75 ? .isButton : [])
		.accessibilityAction {
			if progress <= 0.75 { cancel() }
		}
	}
}
