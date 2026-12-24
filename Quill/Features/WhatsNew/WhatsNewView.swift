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
		Item(icon: "magnifyingglass", title: "Discover", detail: "Every app from your sources on one page, with categories and search."),
		Item(icon: "wrench.and.screwdriver", title: "Tweak Store", detail: "Add tweak sources and inject a saved tweak in one tap."),
		Item(icon: "iphone", title: "My iPhone", detail: "At the top of the Library, see what's installed and when it expires."),
		Item(icon: "externaldrive", title: "App Data", detail: "Back up and restore your apps' saves and files in Settings, Advanced."),
		Item(icon: "arrow.clockwise", title: "Auto-Refresh", detail: "Re-signs and reinstalls apps before they expire."),
		Item(icon: "bolt", title: "Built-in JIT", detail: "Turn on JIT without StikDebug."),
		Item(icon: "qrcode", title: "Install on Another Device", detail: "Scan a QR code to install a signed app over Wi-Fi."),
		Item(icon: "shippingbox", title: "LiveContainer", detail: "Send a Library app to LiveContainer to run it."),
		Item(icon: "bell", title: "Weekly Summary", detail: "A Sunday notification about expiry and updates."),
		Item(icon: "switch.2", title: "Control Center", detail: "A new App Updates control."),
		Item(icon: "trash", title: "Auto-Clean", detail: "Can delete the original IPA after installing.")
	]

	static let fixes: [Item] = [
		Item(icon: "hare", title: "Faster", detail: "Quicker launch, large sources and big IPAs."),
		Item(icon: "square.and.arrow.down", title: "Imports", detail: "Open in and Share to Quill work again on iOS 27."),
		Item(icon: "person.crop.circle", title: "Apple ID", detail: "More reliable sign-in and clearer device errors."),
		Item(icon: "checkmark.shield", title: "Stability", detail: "Fixes for certificates, source sync, restore and crashes.")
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
