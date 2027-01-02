import SwiftUI

/// What an empty Library shows: the ways to add a first app.
struct LibraryEmptyState: View {
	@Binding var isImporting: Bool
	@Binding var isGitHubPresenting: Bool
	@Binding var isDownloading: Bool

	var body: some View {
		QuillEmptyState(
			title: .localized("No Apps"),
			systemImage: "questionmark.app.fill",
			message: .localized("Get started by importing your first IPA file.")
		) {
			VStack(spacing: 10) {
				Button {
					isImporting = true
				} label: {
					Label(.localized("Import from Files"), systemImage: "folder")
						.frame(maxWidth: .infinity)
				}
				.buttonStyle(.borderedProminent)
				Button {
					isGitHubPresenting = true
				} label: {
					Label { Text("Import from GitHub") } icon: { Image("GitHubMark").renderingMode(.template) }
						.frame(maxWidth: .infinity)
				}
				.buttonStyle(.bordered)
				Button {
					isDownloading = true
				} label: {
					Label(.localized("Import from URL"), systemImage: "globe")
						.frame(maxWidth: .infinity)
				}
				.buttonStyle(.bordered)
			}
			.controlSize(.large)
			.frame(maxWidth: 300)
		}
	}
}
