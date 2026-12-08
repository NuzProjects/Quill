import SwiftUI

@MainActor
enum WhatsNew {
	struct Item: Identifiable {
		let icon: String
		let title: String
		let detail: String
		var id: String { title }
	}

	// Betas list only what changed in that beta. Clear and refill these each beta.
	static let features: [Item] = [
		Item(icon: "square.stack", title: "App Store-Style App Pages", detail: "App pages in Sources have a large icon, bold name, developer, GET and share buttons, and an info strip with version, size, category and last update."),
		Item(icon: "photo", title: "Clear Banners", detail: "App page headers use the source's own header image and news cards are no longer blurred or darkened."),
		Item(icon: "wrench.and.screwdriver", title: "New Sources Tools Icon", detail: "The tools menu in Sources now uses a wrench and screwdriver instead of circled dots."),
		Item(icon: "puzzlepiece.extension", title: "Extension Removal Warning", detail: "Before signing, Quill lists the extensions it will remove. A wildcard certificate keeps them."),
		Item(icon: "link", title: "Add Sources from Links", detail: "A link that isn't an IPA but is a source is now added as a source instead of failing.")
	]

	static let fixes: [Item] = [
		Item(icon: "calendar.badge.clock", title: "Apple ID Expiry", detail: "Apple ID certificates show the real 7 days instead of about a year, and update after each signing."),
		Item(icon: "rectangle.expand.vertical", title: "Inspect App Spacing", detail: "Removed the large empty gap at the bottom of the Compatibility card.")
	]

	private static let seenKey = "WhatsNew.seenVersion"

	static var version: String { QuillUpdater.shared.currentVersion }

	static var shouldShow: Bool {
		!version.localizedCaseInsensitiveContains("beta") && UserDefaults.standard.string(forKey: seenKey) != version
	}

	static func markSeen() {
		UserDefaults.standard.set(version, forKey: seenKey)
	}
}

struct WhatsNewView: View {
	@Environment(\.dismiss) private var dismiss

	var body: some View {
		VStack(spacing: 0) {
			ScrollView {
				VStack(alignment: .leading, spacing: 26) {
					VStack(alignment: .leading, spacing: 6) {
						Text("What's New")
							.font(.largeTitle.bold())
						Text("Quill \(WhatsNew.version)")
							.font(.title3)
							.foregroundStyle(Color(uiColor: .secondaryLabel))
					}
					.padding(.top, 36)

					if !WhatsNew.features.isEmpty {
						group("New Features", WhatsNew.features)
					}
					if !WhatsNew.fixes.isEmpty {
						group("Bug Fixes", WhatsNew.fixes)
					}
				}
				.padding(.horizontal, 28)
				.padding(.bottom, 24)
			}

			Button {
				dismiss()
			} label: {
				Text("Continue")
					.font(.headline)
					.frame(maxWidth: .infinity)
					.padding(.vertical, 6)
			}
			.buttonStyle(.borderedProminent)
			.controlSize(.large)
			.padding(.horizontal, 28)
			.padding(.bottom, 20)
		}
		.onDisappear { WhatsNew.markSeen() }
	}

	private func group(_ title: String, _ items: [WhatsNew.Item]) -> some View {
		VStack(alignment: .leading, spacing: 18) {
			Text(title)
				.font(.title3.bold())
				.foregroundStyle(.primary)
			ForEach(items) { item in
				HStack(alignment: .top, spacing: 16) {
					Image(systemName: item.icon)
						.font(.title2)
						.foregroundStyle(Color.accentColor)
						.frame(width: 34)
					VStack(alignment: .leading, spacing: 3) {
						Text(item.title).font(.headline)
						Text(item.detail)
							.font(.subheadline)
							.foregroundStyle(Color(uiColor: .secondaryLabel))
							.fixedSize(horizontal: false, vertical: true)
					}
				}
			}
		}
	}
}
