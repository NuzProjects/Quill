import SwiftUI
import AltSourceKit
import NimbleViews

struct VersionHistoryView: View {
	@Environment(\.dismiss) var dismiss
	@ObservedObject private var downloadManager = DownloadManager.shared

	let sourceURL: URL?
	let source: ASRepository
	let app: ASRepository.App
	let versions: [ASRepository.App.Version]

	var body: some View {
		ScrollView {
			LazyVStack(spacing: 12) {
				ForEach(versions) { version in
					VStack(alignment: .leading, spacing: 8) {
						AppVersionInfo(
							version: version.version,
							date: version.date?.date,
							description: version.localizedDescription ?? .localized("No release notes available")
						)

						if version.downloadURL != nil {
							Button {
								_download(version)
								dismiss()
							} label: {
								Text(.localized("Get"))
									.font(.subheadline.weight(.bold))
									.padding(.horizontal, 8)
							}
							.buttonStyle(.bordered)
							.buttonBorderShape(.capsule)
							.disabled(downloadManager.getDownload(by: app.currentUniqueId) != nil)
						}
					}
					.padding(.horizontal)
					.background(Color(.systemBackground))
					.contextMenu {
						if let downloadURL = version.downloadURL {
							Button {
								UIPasteboard.general.string = downloadURL.absoluteString
								ClipboardImport.markOwnCopy()
							} label: {
								Label(.localized("Copy Download URL"), systemImage: "doc.on.clipboard")
							}
						}
					}

					Divider().padding(.horizontal)
				}
			}
			.padding(.top, 8)
		}
		.nbSoftTopEdge()
	}

	private func _download(_ version: ASRepository.App.Version) {
		app.download(version, from: source, at: sourceURL)
	}
}

extension ASRepository.App {
	/// Versions other than the latest one that can actually be downloaded.
	var olderVersions: [Version] {
		(versions ?? []).dropFirst().filter { $0.downloadURL != nil }
	}

	/// Downloads one specific version, keeping track of where it came from.
	func download(_ version: Version, from source: ASRepository, at sourceURL: URL?) {
		guard let url = version.downloadURL else { return }
		let started = DownloadManager.shared.startDownload(
			from: url,
			id: currentUniqueId,
			sourceProvenance: SourceAppProvenance(
				sourceURL: sourceURL,
				repository: source,
				app: self,
				version: version
			)
		)
		started.iconURL = iconURL
	}
}
