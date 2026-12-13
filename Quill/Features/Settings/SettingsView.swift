import SwiftUI
import NimbleViews
import UIKit
import Darwin
import IDeviceSwift

struct SettingsView: View {
	@AppStorage("feather.selectedCert") private var _storedSelectedCert: Int = 0
	@State private var _isGetCertificatePresenting = false
	@State private var _widgetsNeedReinstall = false
	@AppStorage("Feather.installationMethod") private var _installationMethod: Int = 0
	@ObservedObject private var _updater = QuillUpdater.shared
	@FetchRequest(
		entity: CertificatePair.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \CertificatePair.date, ascending: false)],
		animation: .snappy
	) private var _certificates: FetchedResults<CertificatePair>

	private var selectedCertificate: CertificatePair? {
		guard
			_storedSelectedCert >= 0,
			_storedSelectedCert < _certificates.count
		else {
			return nil
		}
		return _certificates[_storedSelectedCert]
	}

	var body: some View {
		NBNavigationView(.localized("Settings")) {
			Form {
				if _widgetsNeedReinstall {
					Section {
						Button {
							QuillUpdater.shared.install()
						} label: {
							Label(.localized("Finish Setting Up Widgets"), systemImage: "square.grid.2x2")
						}
					}
				}

				NBSection(.localized("Certificates")) {
					if let cert = selectedCertificate {
						NavigationLink(destination: CertificateOverviewDetailView(cert: cert)) {
							CertificatesCellView(cert: cert)
						}
					} else if _certificates.isEmpty {
						Button {
							_isGetCertificatePresenting = true
						} label: {
							HStack {
								Label {
									Text("Get a Certificate")
										.foregroundStyle(.primary)
								} icon: {
									Image(systemName: "plus.circle")
										.foregroundStyle(.tint)
								}
								Spacer()
								Image(systemName: "chevron.right")
									.font(.footnote.weight(.semibold))
									.foregroundStyle(.tertiary)
							}
						}
					}
					NavigationLink(destination: CertificatesSettingsView()) {
						Label(.localized("Certificates"), systemImage: "checkmark.seal")
					}
				} footer: {
					Text(.localized("Add and manage certificates used for signing applications, sync them with iCloud, and see when they expire."))
				}

				NBSection(.localized("Features")) {
					NavigationLink(destination: AppearanceView()) {
						Label(.localized("Appearance"), systemImage: "paintbrush")
					}
					NavigationLink(destination: ConfigurationView()) {
						_row(.localized("Signing & Installation"), systemImage: "signature", value: _installationMethod == 1 ? .localized("idevice") : .localized("Server"))
					}
				} footer: {
					Text(.localized("Configure the apps way of installing, its zip compression levels, and custom modifications to apps."))
				}

				_directories()

				NBSection(.localized("GitHub")) {
					Button { UIApplication.open("https://github.com/NuzProjects/Quill") } label: {
						Label { Text("Star on GitHub") } icon: { Image("GitHubMark").renderingMode(.template) }
					}
					Button("Report an Issue", systemImage: "exclamationmark.bubble") {
						UIApplication.open("https://github.com/NuzProjects/Quill/issues/new/choose")
					}
					NavigationLink(destination: DeveloperLogsView()) {
						Label("Developer Logs", systemImage: "ladybug")
					}
					NavigationLink(destination: UpdatesView()) {
						_row(.localized("Updates"), systemImage: "arrow.down.app", value: _updater.currentVersion)
					}
					NavigationLink(destination: AboutView()) {
						Label(.localized("About"), systemImage: "info.circle")
					}
				} footer: {
					Text("Quill is free and open source. A star helps other people find it.")
				}

				NBSection(.localized("Advanced")) {
					NavigationLink(destination: DataTransferView()) {
						Label(.localized("Data"), systemImage: "externaldrive")
					}
				} footer: {
					Text(.localized("Back up, restore or move your data, or reset sources, certificates, apps, and general contents."))
				}
				.symbolVariant(.fill)
			}
			.nbReadableWidth()
			.onAppear {
				_repairSelectedCertificate()
				CertificateExpiry.refresh()
				_widgetsNeedReinstall = ExtensionHealth.state == .needsReinstall
			}
			.onChange(of: _certificates.count) { _ in _repairSelectedCertificate() }
			.onChange(of: _storedSelectedCert) { _ in CertificateExpiry.refresh() }
			.navigationDestination(isPresented: $_updater.openUpdatesPage) { UpdatesView() }
			.sheet(isPresented: $_isGetCertificatePresenting) {
				GetCertificateView()
					.presentationDetents([.medium, .large])
					.presentationDragIndicator(.visible)
			}
		}
	}
}

extension SettingsView {
	private func _repairSelectedCertificate() {
		guard !_certificates.isEmpty, !_certificates.indices.contains(_storedSelectedCert) else { return }
		_storedSelectedCert = 0
	}

	private func _row(_ title: String, systemImage: String, value: String) -> some View {
		HStack {
			Label(title, systemImage: systemImage)
			Spacer()
			Text(value)
				.foregroundStyle(.secondary)
		}
	}

	@ViewBuilder
	private func _directories() -> some View {
		Section {
			Menu {
				Button(.localized("Open Documents"), systemImage: "folder") {
					UIApplication.open(URL.documentsDirectory.toSharedDocumentsURL()!)
				}
				Button(.localized("Open Archives"), systemImage: "folder") {
					UIApplication.open(FileManager.default.archives.toSharedDocumentsURL()!)
				}
				Button(.localized("Open Certificates"), systemImage: "folder") {
					UIApplication.open(FileManager.default.certificates.toSharedDocumentsURL()!)
				}
			} label: {
				Label(.localized("Open Files"), systemImage: "folder")
			}
		} footer: {
			Text(String.localized("Quick links to Quill's files in the Files app."))
		}
	}
}
