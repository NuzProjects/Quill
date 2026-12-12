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
								image.appIconStyle(size: 104, isCircle: false)
							} else {
								standardIcon
							}
						}
					} else {
						standardIcon
					}

					VStack(alignment: .leading, spacing: 2) {
						Text(app.currentName)
							.font(.title2.bold())
							.foregroundColor(.primary)
							.lineLimit(2)
						Text(app.developer ?? source.name ?? "")
							.font(.subheadline)
							.foregroundColor(Color(uiColor: .secondaryLabel))
							.lineLimit(1)

						Spacer(minLength: 8)

						HStack {
							DownloadButtonView(sourceURL: sourceURL, source: source, app: app)
							Spacer()
							Button {
								UIActivityViewController.show(activityItems: [_shareText])
							} label: {
								Image(systemName: "square.and.arrow.up")
									.font(.title3)
							}
							.buttonStyle(.borderless)
						}
					}
					.frame(maxWidth: .infinity, alignment: .leading)
					.frame(minHeight: 104)
				}

				_infoStrip(app: app)

				if let screenshotURLs = app.screenshotURLs {
					NBSection(.localized("Screenshots")) {
						_screenshots(screenshotURLs: screenshotURLs)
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
					NBSection(.localized("Permissions")) {
						Group {
							if let entitlements = appPermissions.entitlements {
								NBTitleWithSubtitleView(
									title: .localized("Entitlements"),
									subtitle: entitlements.map(\.name).joined(separator: "\n")
								)
							} else {
								Text(.localized("No Entitlements listed."))
									.font(.subheadline)
									.foregroundStyle(Color(uiColor: .secondaryLabel))
							}
							if let privacyItems = appPermissions.privacy {
								ForEach(privacyItems, id: \.self) { item in
									NBTitleWithSubtitleView(
										title: item.name,
										subtitle: item.usageDescription
									)
								}
							} else {
								Text(.localized("No Privacy Permissions listed."))
									.font(.subheadline)
									.foregroundStyle(Color(uiColor: .secondaryLabel))
							}
						}
						.padding()
						.background(
							RoundedRectangle(cornerRadius: 18, style: .continuous)
								.fill(Color(.quaternarySystemFill))
						)
					}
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
			NBToolbarButton(
				systemImage: "square.and.arrow.up",
				placement: .topBarTrailing
			) {
				UIActivityViewController.show(activityItems: [_shareText])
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

	private var _shareText: String {
		"""
		\(app.currentName) - \(app.currentVersion ?? "0")
		\(app.currentDescription ?? .localized("An awesome application"))
		---
		\(source.website?.absoluteString ?? source.name ?? "")
		"""
	}

	var standardIcon: some View {
		Image("App_Unknown").appIconStyle(size: 104, isCircle: false)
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
