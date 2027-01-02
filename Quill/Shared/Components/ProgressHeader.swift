import SwiftUI

/// Progress for signing, importing and downloading, shown at the top of the screen above the tabs
/// the way Feather shows downloads: the name, a thin linear bar and a percentage. Several jobs show
/// the first one with a "+N" count. Quill's own update still uses the install-style popup.
struct ProgressHeaderView: View {
	@ObservedObject private var signing = SigningProgress.shared
	@ObservedObject private var imports = ImportProgress.shared
	@ObservedObject private var downloads = DownloadManager.shared
	@State private var failure: SigningFailure?

	private struct Row {
		var name: String
		var title: String
		var fraction: Double
		var failed = false
		var failure: SigningFailure?
	}

	private var rows: [Row] {
		var result: [Row] = []
		for job in signing.visibleJobs where !job.isUpdate {
			let failed = job.stage == .failed
			result.append(Row(
				name: job.name,
				title: failed ? (job.failureReason ?? job.stage.title) : job.stage.title,
				fraction: job.stage.fraction,
				failed: failed,
				failure: failed ? SigningFailure(appName: job.name, icon: job.icon, error: job.failureDetail ?? job.failureReason ?? job.stage.title) : nil
			))
		}
		for download in downloads.downloads {
			result.append(Row(name: download.displayName ?? download.fileName, title: String.localized("Downloading"), fraction: download.overallProgress))
		}
		for job in imports.jobs where !job.isUpdate {
			result.append(Row(name: job.name, title: String.localized("Importing"), fraction: job.fraction))
		}
		return result
	}

	var body: some View {
		let rows = rows
		ZStack {
			if let row = rows.first {
				VStack(spacing: 6) {
					HStack {
						Text(row.name).font(.subheadline.weight(.semibold)).lineLimit(1)
						Spacer()
						if rows.count > 1 {
							Text("+\(rows.count - 1)").font(.caption).foregroundStyle(.secondary)
						}
					}
					ProgressView(value: min(1, max(0, row.failed ? 0 : row.fraction)))
						.progressViewStyle(.linear)
						.tint(row.failed ? .red : .accentColor)
						.accessibilityLabel("\(row.title), \(row.name)")
					HStack {
						Text(row.title).font(.caption).foregroundStyle(row.failed ? Color.red : Color.secondary).lineLimit(1)
						Spacer()
						if let failure = row.failure {
							Button(String.localized("Details")) { self.failure = failure }.font(.caption.weight(.semibold))
						} else {
							Text("\(Int(min(1, max(0, row.fraction)) * 100))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
						}
					}
				}
				.padding(.horizontal, 16)
				.padding(.vertical, 10)
				.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
				.padding(.horizontal, 12)
				.padding(.top, 4)
				.transition(.move(edge: .top).combined(with: .opacity))
			}
		}
		.animation(.spring(), value: rows.count)
		.sheet(item: $failure) { SigningFailureView(failure: $0) }
	}
}

/// Animates the whole screen when the header comes or goes, so the tabs below slide with it
/// instead of jumping. The header's own animation only reaches the header.
struct ProgressHeaderAnimation: ViewModifier {
	@ObservedObject private var signing = SigningProgress.shared
	@ObservedObject private var imports = ImportProgress.shared
	@ObservedObject private var downloads = DownloadManager.shared

	private var isShowing: Bool {
		!downloads.downloads.isEmpty
		|| signing.visibleJobs.contains { !$0.isUpdate }
		|| imports.jobs.contains { !$0.isUpdate }
	}

	func body(content: Content) -> some View {
		content.animation(.easeInOut(duration: 0.3), value: isShowing)
	}
}
