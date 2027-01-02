import SwiftUI
import NimbleViews
import Zsign

struct LibraryInfoView: View {
	var app: AppInfoPresentable

	var body: some View {
		NBNavigationView(app.name ?? "", displayMode: .inline) {
			List {
				Section {} header: {
					FRAppIconView(app: app)
						.frame(maxWidth: .infinity, alignment: .center)
				}

				Section {
					NavigationLink {
						AppInspectorView(app: app)
					} label: {
						Label(.localized("Inspect App"), systemImage: "magnifyingglass")
					}
				} footer: {
					Text(.localized("See where the app's size comes from, what it needs to run and which permissions it can ask for."))
				}

				_infoSection(for: app)
				_certSection(for: app)
				_bundleSection(for: app)
				_executableSection(for: app)

				Section {
					Button(.localized("Open in Files"), systemImage: "folder") {
						if let url = Storage.shared.getUuidDirectory(for: app)?.toSharedDocumentsURL() { UIApplication.open(url) }
					}
				}
			}
			.toolbar {
				NBToolbarButton(role: .close)
			}
		}
	}
}

extension LibraryInfoView {
	@ViewBuilder
	private func _infoSection(for app: AppInfoPresentable) -> some View {
		NBSection(.localized("Info")) {
			if let name = app.name {
				_infoCell(.localized("Name"), desc: name)
			}

			if let ver = app.version {
				_infoCell(.localized("Version"), desc: ver)
			}

			if let id = app.identifier {
				_infoCell(.localized("Identifier"), desc: id)
			}

			if let date = app.date {
				_infoCell(.localized("Date Added"), desc: date.formatted())
			}

			if
				let metadata = Storage.shared.sourceMetadata(for: app),
				let sourceName = metadata.sourceRepositoryName ?? metadata.sourceRepositoryURL?.host
			{
				_infoCell(.localized("Source"), desc: sourceName)
			}

			if
				let name = app.name,
				let appDirectory = Storage.shared.getAppDirectory(for: app),
				let appMinimumOS = Bundle(url: appDirectory)?.minimumOSVersion
			{
				_infoCell(.localized("Minimum OS"), desc: appMinimumOS)
			}
		}
	}

	@ViewBuilder
	private func _certSection(for app: AppInfoPresentable) -> some View {
		if let cert = Storage.shared.getCertificate(from: app) {
			NBSection(.localized("Certificate")) {
				CertificatesCellView(
					cert: cert
				)
			}
		}
	}

	@ViewBuilder
	private func _bundleSection(for app: AppInfoPresentable) -> some View {
		NBSection(.localized("Bundle")) {
			NavigationLink(.localized("Alternative Icons")) {
				SigningAlternativeIconView(app: app, appIcon: .constant(nil), isModifing: .constant(false))
			}
			NavigationLink(.localized("Frameworks & PlugIns")) {
				SigningFrameworksView(app: app, options: .constant(nil))
			}
		}
	}

	@ViewBuilder
	private func _executableSection(for app: AppInfoPresentable) -> some View {
		NBSection(.localized("Executable")) {
			NavigationLink(.localized("Dylibs")) {
				SigningDylibView(app: app, options: .constant(nil))
			}
			NavigationLink(.localized("Export Libraries")) {
				ExportLibrariesView(app: app)
			}
			NavigationLink(.localized("Entitlements")) {
				if
					let directory = Storage.shared.getAppDirectory(for: app),
					let path = Bundle(url: directory)?.executableURL?.path,
					let data = LCGetMachOEntitlements(path),
					let rawDict = (try? PropertyListSerialization.propertyList(
						from: data,
						options: [],
						format: nil
					)) as? [String: Any]
				{
					let binaryEntitlementsDict = rawDict.mapValues { AnyCodable($0) }
					CertificatesInfoEntitlementView(entitlements: binaryEntitlementsDict)
				} else {
					Text(.localized("No Entitlements listed."))
						.font(.footnote)
						.foregroundColor(.disabled())
				}
			}
		}
	}

	@ViewBuilder
	private func _infoCell(_ title: String, desc: String) -> some View {
		LabeledContent(title) {
			Text(desc)
		}
		.copyableText(desc)
	}
}
