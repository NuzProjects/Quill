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
	// Stable releases summarize the whole version.
	static let features: [Item] = [
		Item(icon: "link", title: "Pair Without a Computer", detail: "On iOS 27, Quill makes the pairing file on your iPhone."),
		Item(icon: "checklist", title: "Setup", detail: "See what's done and what's left in Settings."),
		Item(icon: "clock.badge.exclamationmark", title: "Expiry Warning", detail: "The Library warns before an app stops opening."),
		Item(icon: "iphone", title: "Tidier My iPhone", detail: "Shorter text and a faster VPN prompt.")
	]

	static let fixes: [Item] = [
		Item(icon: "person.crop.circle", title: "Apple ID Sign-In", detail: "No more wrong account errors or endless spinning."),
		Item(icon: "arrow.down.app", title: "Installs", detail: "One failed install no longer breaks the ones after it.")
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
				// Without this, short content is centered in the scroll view.
				.frame(maxWidth: .infinity, alignment: .leading)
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
