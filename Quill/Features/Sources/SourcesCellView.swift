import SwiftUI
import NimbleViews
import NukeUI

struct SourcesCellView: View {
	@ObservedObject private var viewModel = SourcesViewModel.shared
	@ObservedObject private var pinned = PinnedSources.shared

	var source: AltSource

	private static let relativeFormatter = RelativeDateTimeFormatter()

	private var lastUpdated: Date? {
		viewModel.sources[source]?.apps.compactMap { $0.currentDate?.date }.max()
	}

	private var subtitle: String {
		let url = source.sourceURL?.absoluteString ?? ""
		guard let lastUpdated else { return url }
		let relative = Self.relativeFormatter.localizedString(for: lastUpdated, relativeTo: Date())
		return "Updated \(relative)\n\(url)"
	}

	var body: some View {
		HStack {
			FRIconCellView(
				title: source.name ?? .localized("Unknown"),
				subtitle: subtitle,
				iconUrl: source.iconURL
			)
			if pinned.contains(source.sourceURL) {
				Image(systemName: "pin.fill")
					.font(.footnote)
					.foregroundStyle(.secondary)
					.accessibilityLabel(String.localized("Pinned"))
			}
		}
		.swipeActions(edge: .leading) {
			_pinButton(for: source)
				.tint(.orange)
		}
		.swipeActions {
			_actions(for: source)
			_contextActions(for: source)
		}
		.contextMenu {
			_pinButton(for: source)
			_contextActions(for: source)
			Divider()
			_actions(for: source)
		}
	}
}

extension SourcesCellView {
	private func _pinButton(for source: AltSource) -> some View {
		let isPinned = pinned.contains(source.sourceURL)
		return Button(isPinned ? String.localized("Unpin") : String.localized("Pin"), systemImage: isPinned ? "pin.slash" : "pin") {
			withAnimation(.snappy) { pinned.toggle(source.sourceURL) }
		}
	}

	@ViewBuilder
	private func _actions(for source: AltSource) -> some View {
		Button(.localized("Delete"), systemImage: "trash", role: .destructive) {
			Storage.shared.deleteSource(for: source)
		}
	}

	@ViewBuilder
	private func _contextActions(for source: AltSource) -> some View {
		Button(.localized("Copy"), systemImage: "doc.on.doc") {
			UIPasteboard.general.string = source.sourceURL?.absoluteString
			ClipboardImport.markOwnCopy()
		}
	}
}
