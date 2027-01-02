import SwiftUI
import Combine
import AltSourceKit
import NimbleViews
import NukeUI

struct SourceAppsDetailView: View {
	@ObservedObject var downloadManager = DownloadManager.shared
	@State private var _downloadProgress: Double = 0
	@State var cancellable: AnyCancellable?
	@State private var _isScreenshotPreviewPresented: Bool = false
	@State private var _selectedScreenshotIndex: Int = 0

	var currentDownload: Download? {
		downloadManager.getDownload(by: app.currentUniqueId)
	}

	let sourceURL: URL?
	let source: ASRepository
	let app: ASRepository.App

	var body: some View {
		ScrollView {
			if #available(iOS 18, *) {
				_header().flexibleHeaderContent()
			}

			VStack(alignment: .leading, spacing: 16) {
				HStack(alignment: .top, spacing: 16) {
					if let iconURL = app.iconURL {
						LazyImage(url: iconURL) { state in
							if let image = state.image {
								image.appIconStyle(size: 120, isCircle: false)
							} else {
								standardIcon
							}
						}
					} else {
						standardIcon
					}

					VStack(alignment: .leading, spacing: 2) {
						Text(app.currentName)
							.font(.title.bold())
							.foregroundColor(.primary)
							.lineLimit(2)
						Text(app.developer ?? source.name ?? "")
							.font(.subheadline)
							.foregroundColor(Color(uiColor: .secondaryLabel))
							.lineLimit(1)

						Spacer(minLength: 8)

						HStack {
							DownloadButtonView(sourceURL: sourceURL, source: source, app: app)
							if currentDownload == nil, !app.olderVersions.isEmpty {
								_olderVersionsMenu()
							}
							Spacer()
						}
					}
					.frame(maxWidth: .infinity, alignment: .leading)
					.frame(minHeight: 120)
				}

				_infoStrip(app: app)

				if let screenshotURLs = app.screenshotURLs {
					NBSection(.localized("Screenshots")) {
						_screenshots(screenshotURLs: screenshotURLs)
					}

					Divider()
				}

				if let appDesc = app.localizedDescription {
					NBSection(.localized("Description")) {
						VStack(alignment: .leading, spacing: 2) {
							ExpandableText(text: appDesc, lineLimit: 3)
						}
						.frame(maxWidth: .infinity, alignment: .leading)
					}

					Divider()
				}

				if
					let currentVer = app.currentVersion,
					let whatsNewDesc = app.currentAppVersion?.localizedDescription
				{
					NBSection(.localized("What's New")) {
						AppVersionInfo(
							version: currentVer,
							date: app.currentDate?.date,
							description: whatsNewDesc
						)
						_versionHistoryLink()
					}

					Divider()
				} else if !app.olderVersions.isEmpty {
					_versionHistoryLink()
						.frame(maxWidth: .infinity, alignment: .leading)

					Divider()
				}

				NBSection(.localized("Information")) {
					VStack(spacing: 12) {
						if let sourceName = source.name {
							_infoRow(title: .localized("Source"), value: sourceName)
						}

						if let developer = app.developer {
							_infoRow(title: .localized("Developer"), value: developer)
						}

						if let size = app.size {
							_infoRow(title: .localized("Size"), value: size.formattedByteCount)
						}

						if let category = app.category {
							_infoRow(title: .localized("Category"), value: category.capitalized)
						}

						if let version = app.currentVersion {
							_infoRow(title: .localized("Version"), value: version)
						}

						if let date = app.currentDate?.date {
							_infoRow(title: .localized("Updated"), value: DateFormatter.localizedString(from: date, dateStyle: .medium, timeStyle: .none))
						}

						if let bundleId = app.id {
							_infoRow(title: .localized("Identifier"), value: bundleId)
						}
					}
				}

				if let appPermissions = app.appPermissions {
					_permissionsSection(appPermissions)
				}
			}
			.padding([.horizontal, .bottom])
			.frame(maxWidth: 820)
			.frame(maxWidth: .infinity)
			.padding(.top, {
				if #available(iOS 18, *) {
					8
				} else {
					0
				}
			}())
		}
		.flexibleHeaderScrollView()
		.shouldSetInset()
		.toolbar {
			ToolbarItem(placement: .topBarTrailing) {
				Button {
					UIActivityViewController.show(activityItems: [_shareText])
				} label: {
					Image(systemName: "square.and.arrow.up")
						.symbolRenderingMode(.monochrome)
						.symbolVariant(.none)
						.fontWeight(.regular)
				}
				.accessibilityLabel(String.localized("Share"))
			}
		}
		.fullScreenCover(isPresented: $_isScreenshotPreviewPresented) {
			if let screenshotURLs = app.screenshotURLs {
				ScreenshotPreviewView(
					screenshotURLs: screenshotURLs,
					initialIndex: _selectedScreenshotIndex
				)
			}
		}
	}

	/// Sits beside Get, which always installs the latest version.
	private func _olderVersionsMenu() -> some View {
		Menu {
			Section(.localized("Older Versions")) {
				ForEach(app.olderVersions) { version in
					Button {
						app.download(version, from: source, at: sourceURL)
					} label: {
						Text(_menuTitle(version))
						if let date = version.date?.date {
							Text(date.formatted(date: .abbreviated, time: .omitted))
						}
					}
				}
			}
		} label: {
			Image(systemName: "chevron.down")
				.font(.subheadline.weight(.bold))
				.frame(width: 34, height: 34)
				.background(Color(uiColor: .secondarySystemFill))
				.clipShape(Circle())
		}
		.accessibilityLabel(Text(.localized("Older Versions")))
	}

	/// Adds the build number only when two entries share a version number.
	private func _menuTitle(_ version: ASRepository.App.Version) -> String {
		if
			let build = version.build,
			(app.versions ?? []).filter({ $0.version == version.version }).count > 1
		{
			return "\(version.version) (\(build))"
		}
		return version.version
	}

	@ViewBuilder
	private func _versionHistoryLink() -> some View {
		if let versions = app.versions {
			NavigationLink(
				destination: VersionHistoryView(
					sourceURL: sourceURL,
					source: source,
					app: app,
					versions: versions
				)
					.navigationTitle(.localized("Version History"))
					.navigationBarTitleDisplayMode(.large)
			) {
				Text(.localized("Version History"))
			}
		}
	}

	private var _shareText: String {
		"""
		\(app.currentName) - \(app.currentVersion ?? "0")
		\(app.currentDescription ?? .localized("An awesome application"))
		---
		\(source.website?.absoluteString ?? source.name ?? "")
		"""
	}

	var standardIcon: some View {
		Image("App_Unknown").appIconStyle(size: 120, isCircle: false)
	}

	var standardHeader: some View {
		Image("App_Unknown")
			.resizable()
			.aspectRatio(contentMode: .fill)
			.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
			.clipped()
	}
}

extension SourceAppsDetailView {
	private struct PermissionRow: Identifiable {
		let id = UUID()
		let icon: String
		let title: String
		let detail: String
	}

	private func _plainPrivacy(_ key: String, fallback: String?) -> (String, String, String) {
		let k = key.lowercased()
		let table: [(String, String, String, String)] = [
			("camera", "camera", "Camera", "Can use your camera."),
			("microphone", "mic", "Microphone", "Can record audio with your microphone."),
			("photolibrary", "photo.on.rectangle", "Photos", "Can access your photo library."),
			("location", "location", "Location", "Can see where you are."),
			("contacts", "person.crop.circle", "Contacts", "Can read your contacts."),
			("calendars", "calendar", "Calendar", "Can read or change your calendar."),
			("reminders", "checklist", "Reminders", "Can read or change your reminders."),
			("bluetooth", "dot.radiowaves.left.and.right", "Bluetooth", "Can connect to Bluetooth devices."),
			("localnetwork", "network", "Local Network", "Can find and talk to devices on your Wi-Fi."),
			("faceid", "faceid", "Face ID", "Can use Face ID to unlock things."),
			("motion", "figure.walk", "Motion", "Can read motion and fitness activity."),
			("health", "heart", "Health", "Can read or write Health data."),
			("speech", "waveform", "Speech", "Can turn your speech into text."),
			("homekit", "house", "Home", "Can control your smart home devices."),
			("music", "music.note", "Media Library", "Can access your music and media."),
			("tracking", "eye", "Tracking", "Can track you across other apps and websites."),
			("nfc", "wave.3.right", "NFC", "Can read NFC tags.")
		]
		if let m = table.first(where: { k.contains($0.0) }) {
			return (m.1, m.2, fallback?.isEmpty == false ? fallback! : m.3)
		}
		return ("hand.raised", key, fallback ?? "Asks for this permission.")
	}

	private func _plainEntitlement(_ name: String) -> (String, String, String) {
		let k = name.lowercased()
		let table: [(String, String, String, String)] = [
			("vpn", "lock.shield", "VPN", "Can set up a VPN or network tunnel."),
			("networking.wifi", "wifi", "Wi-Fi", "Can read and manage Wi-Fi information."),
			("network-extension", "network", "Network Control", "Can filter or change network traffic."),
			("app-groups", "square.grid.2x2", "Shared Data", "Can share data with its own widgets and extensions."),
			("icloud", "icloud", "iCloud", "Can store data in iCloud."),
			("keychain", "key", "Saved Passwords", "Can save and read its own secure items."),
			("push", "bell.badge", "Notifications", "Can send you push notifications."),
			("aps-environment", "bell.badge", "Notifications", "Can send you push notifications."),
			("associated-domains", "link", "Website Links", "Can open links from its own websites."),
			("healthkit", "heart", "Health", "Can read or write Health data."),
			("homekit", "house", "Home", "Can control your smart home devices."),
			("siri", "mic.circle", "Siri", "Works with Siri and Shortcuts."),
			("increased-memory", "memorychip", "More Memory", "Can use extra memory."),
			("extended-virtual", "memorychip", "More Memory", "Can use extra memory."),
			("get-task-allow", "ladybug", "Debugging", "Can be attached to a debugger."),
			("application-identifier", "app.badge", "App Identity", "Identifies the app to iOS."),
			("team-identifier", "person.2", "Developer Team", "Identifies who built the app."),
			("applesignin", "person.badge.key", "Sign in with Apple", "Can offer Sign in with Apple."),
			("wallet", "wallet.pass", "Wallet", "Can add passes to Wallet."),
			("carplay", "car", "CarPlay", "Works with CarPlay."),
			("nfc", "wave.3.right", "NFC", "Can read NFC tags.")
		]
		if let m = table.first(where: { k.contains($0.0) }) { return (m.1, m.2, m.3) }
		return ("checkmark.shield", name, "Extra capability the app asks iOS for.")
	}

	@ViewBuilder
	private func _permissionsSection(_ perms: ASRepository.AppPermissions) -> some View {
		let rows: [PermissionRow] =
			(perms.privacy ?? []).map { item in
				let m = _plainPrivacy(item.name, fallback: item.usageDescription)
				return PermissionRow(icon: m.0, title: m.1, detail: m.2)
			}
			+ (perms.entitlements ?? []).map { ent in
				let m = _plainEntitlement(ent.name)
				return PermissionRow(icon: m.0, title: m.1, detail: m.2)
			}
		NBSection(.localized("App Permissions")) {
			if rows.isEmpty {
				Text(.localized("This app doesn't list any permissions."))
					.font(.subheadline)
					.foregroundStyle(Color(uiColor: .secondaryLabel))
			} else {
				VStack(spacing: 0) {
					ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
						HStack(alignment: .top, spacing: 14) {
							Image(systemName: row.icon)
								.font(.title3)
								.foregroundStyle(Color.accentColor)
								.frame(width: 30)
							VStack(alignment: .leading, spacing: 2) {
								Text(row.title).font(.body.weight(.semibold))
								Text(row.detail)
									.font(.subheadline)
									.foregroundStyle(Color(uiColor: .secondaryLabel))
							}
							Spacer(minLength: 0)
						}
						.padding(.vertical, 12)
						if index < rows.count - 1 { Divider().padding(.leading, 44) }
					}
				}
				.padding(.horizontal, 16)
				.background(
					RoundedRectangle(cornerRadius: 18, style: .continuous)
						.fill(Color(.secondarySystemGroupedBackground))
				)
			}
		}
	}

	@available(iOS 18.0, *)
	@ViewBuilder
	private func _header() -> some View {
		ZStack {
			if let bannerURL = source.headerURL ?? source.currentIconURL {
				LazyImage(url: bannerURL) { state in
					if let image = state.image {
						image.resizable()
							.aspectRatio(contentMode: .fill)
							.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
							.clipped()
					} else {
						standardHeader
					}
				}
			} else {
				standardHeader
			}
		}
	}

	/// App Store style row of facts under the title: label on top, value below, divided by hairlines.
	private func _infoItems(app: ASRepository.App) -> [(String, String)] {
		var items: [(String, String)] = []
		if let version = app.currentVersion { items.append((String.localized("Version"), version)) }
		if let size = app.size { items.append((String.localized("Size"), size.formattedByteCount)) }
		if let category = app.category { items.append((String.localized("Category"), category.capitalized)) }
		if let date = app.currentDate?.date {
			items.append((String.localized("Updated"), DateFormatter.localizedString(from: date, dateStyle: .medium, timeStyle: .none)))
		}
		return items
	}

	@ViewBuilder
	private func _infoStrip(app: ASRepository.App) -> some View {
		let items = _infoItems(app: app)
		if !items.isEmpty {
			ScrollView(.horizontal, showsIndicators: false) {
				HStack(spacing: 0) {
					ForEach(items.indices, id: \.self) { index in
						if index > 0 {
							Divider().frame(height: 32)
						}
						VStack(spacing: 4) {
							Text(items[index].0.uppercased())
								.font(.caption2.weight(.semibold))
								.foregroundStyle(Color(uiColor: .secondaryLabel))
							Text(items[index].1)
								.font(.callout.weight(.semibold))
								.foregroundStyle(Color(uiColor: .secondaryLabel))
								.lineLimit(1)
						}
						.padding(.horizontal, 18)
					}
				}
				.padding(.vertical, 4)
			}
			Divider()
		}
	}

	@ViewBuilder
	private func _infoRow(title: String, value: String) -> some View {
		LabeledContent(title, value: value)
		Divider()
	}

	@ViewBuilder
	private func _screenshots(screenshotURLs: [URL]) -> some View {
		ScrollView(.horizontal, showsIndicators: false) {
			HStack(spacing: 12) {
				ForEach(screenshotURLs.indices, id: \.self) { index in
					let url = screenshotURLs[index]
					LazyImage(url: url) { state in
						if let image = state.image {
							image
								.resizable()
								.aspectRatio(contentMode: .fit)
								.frame(
									maxWidth: UIScreen.main.bounds.width - 32,
									maxHeight: 400
								)
								.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
								.overlay {
									RoundedRectangle(cornerRadius: 22, style: .continuous)
										.strokeBorder(.gray.opacity(0.3), lineWidth: 1)
								}
								.onTapGesture {
									_selectedScreenshotIndex = index
									_isScreenshotPreviewPresented = true
								}
								.accessibilityElement()
								.accessibilityLabel(String(format: .localized("Screenshot %ld"), index + 1))
								.accessibilityAddTraits([.isButton, .isImage])
								.accessibilityAction {
									_selectedScreenshotIndex = index
									_isScreenshotPreviewPresented = true
								}
						}
					}
				}
			}
			.padding(.horizontal)
			.compatScrollTargetLayout()
		}
		.compatScrollTargetBehavior()
		.padding(.horizontal, -16)
	}
}
