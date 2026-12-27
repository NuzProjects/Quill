import SwiftUI
import NimbleViews
import UIKit
import Darwin
import IDeviceSwift
import Zip

struct SettingsView: View {
	@AppStorage("feather.selectedCert") private var _storedSelectedCert: Int = 0
	@State private var _isGetCertificatePresenting = false
	@State private var _widgetsNeedReinstall = false
	@AppStorage("Feather.installationMethod") private var _installationMethod: Int = 0
	@AppStorage("Feather.compressionLevel") private var _compressionLevel: Int = ZipCompression.DefaultCompression.rawValue
	@AppStorage("Feather.useShareSheetForArchiving") private var _useShareSheet: Bool = false
	@AppStorage("Quill.signAfterOpening") private var _signAfterOpening: Bool = true
	@AppStorage(AutoClean.enabledKey) private var _deleteOriginal = false
	@AppStorage(WeeklySummary.enabledKey) private var _weeklySummary = false
	@AppStorage(SourceNews.enabledKey) private var _sourceNews = false
	@AppStorage(RefreshStore.enabledKey) private var _autoRefresh = false
	@State private var _currentIcon: String? = UIApplication.shared.alternateIconName
	@ObservedObject private var _updater = QuillUpdater.shared
	@StateObject private var _setup = SetupModel()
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

				Section {
					NavigationLink(destination: SetupView(model: _setup)) {
						_row(.localized("Setup"), systemImage: "checklist", value: _setupValue)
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
					NavigationLink(destination: CertificatesView()) {
						Label(.localized("All Certificates"), systemImage: "checkmark.seal")
					}
					NavigationLink(destination: CertificateSyncView()) {
						Label(.localized("iCloud Sync"), systemImage: "icloud")
					}
				} footer: {
					Text(.localized("Add and manage certificates used for signing applications and sync them with iCloud. Quill notifies you 3 days and 1 day before the certificate in use expires, and checks for revocation in the background."))
				}

				NBSection(.localized("Notifications")) {
					Toggle(.localized("Source Updates"), systemImage: "globe.desk", isOn: $_sourceNews)
					Toggle(.localized("Weekly Summary"), systemImage: "bell", isOn: $_weeklySummary)
				} footer: {
					Text(.localized("Source Updates tells you when your sources add apps or new versions. iOS decides how often Quill can check in the background. Weekly Summary is one notification on Sunday mornings with what's expiring, which apps have updates and how your certificates are doing."))
				}

				NBSection(.localized("Appearance")) {
					NavigationLink(destination: AppearanceView()) {
						Label(.localized("Theme & Sources"), systemImage: "paintbrush")
					}
					NavigationLink(destination: AppIconView(currentIcon: $_currentIcon)) {
						Label(.localized("App Icon"), systemImage: "app.badge")
					}
					NavigationLink(destination: NavigatorView()) {
						Label(.localized("Navigator"), systemImage: "dock.rectangle")
					}
				}

				NBSection(.localized("Signing")) {
					NavigationLink(destination: DefaultSigningOptionsView()) {
						Label(.localized("Default Signing Options"), systemImage: "slider.horizontal.3")
					}
					NavigationLink(destination: TweakStoreView()) {
						Label(.localized("Tweaks"), systemImage: "puzzlepiece.extension")
					}
					NavigationLink(destination: DisplayNameRulesView()) {
						Label(.localized("Display Names"), systemImage: "character.cursor.ibeam")
					}
					NavigationLink(destination: IdentifierRulesView()) {
						Label(.localized("Identifiers"), systemImage: "person.text.rectangle")
					}
				} footer: {
					Text(.localized("Choose the options applied to every app you sign, and set rules for automatically replacing the Bundle ID or Display Name."))
				}

				NBSection(.localized("Installation")) {
					NavigationLink(destination: InstallationSettingsView()) {
						_row(.localized("Installation Method"), systemImage: "arrow.down.app", value: _installationMethod == 1 ? .localized("idevice") : .localized("Server"))
					}
					NavigationLink(destination: AutoRefreshView()) {
						_row(.localized("Auto-Refresh"), systemImage: "arrow.clockwise", value: _autoRefresh ? .localized("On") : .localized("Off"))
					}
					Toggle(.localized("Sign Right After Opening"), systemImage: "signature", isOn: $_signAfterOpening)
					Toggle(.localized("Delete Original After Installing"), systemImage: "trash", isOn: $_deleteOriginal)
					NavigationLink(destination: JITView()) {
						Label(.localized("Built-in JIT"), systemImage: "bolt")
					}
				} footer: {
					Text(.localized("When you share an IPA to Quill from Safari, Files or another app, the signing screen opens as soon as it's imported.") + "\n\n" + .localized("Delete Original After Installing removes the imported IPA once its signed app is installed. The signed copy stays in your Library."))
				}

				NBSection(.localized("Export")) {
					Picker(.localized("Compression Level"), systemImage: "archivebox", selection: $_compressionLevel) {
						ForEach(ZipCompression.allCases, id: \.rawValue) { level in
							Text(level.label).tag(level)
						}
					}
					Toggle(.localized("Show Sheet when Exporting"), systemImage: "square.and.arrow.up", isOn: $_useShareSheet)
				} footer: {
					Text(.localized("Toggling show sheet will present a share sheet after exporting to your files."))
				}

				NBSection(.localized("GitHub")) {
					Button { UIApplication.open("https://github.com/NuzProjects/Quill") } label: {
						Label { Text("Star on GitHub") } icon: { Image("GitHubMark").renderingMode(.template) }
					}
					Button(.localized("Share Quill"), systemImage: "square.and.arrow.up") {
						UIActivityViewController.show(activityItems: [URL(string: "https://quill.madebynuz.dev")!])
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
					NavigationLink(destination: AppDataView()) {
						Label(.localized("App Data"), systemImage: "arrow.counterclockwise.circle")
					}
					NavigationLink(destination: DataTransferView()) {
						Label(.localized("Data"), systemImage: "externaldrive")
					}
				} footer: {
					Text(.localized("App Data keeps the saves and files of your installed apps. Data backs up, restores or moves what's in Quill, or resets it."))
				}
			}
			.nbReadableWidth()
			.onAppear {
				_repairSelectedCertificate()
				CertificateExpiry.refresh()
				_widgetsNeedReinstall = ExtensionHealth.state == .needsReinstall
				Task { await _setup.refresh() }
			}
			.onChange(of: _certificates.count) { _ in _repairSelectedCertificate() }
			.onChange(of: _sourceNews) { isOn in
				Task {
					guard isOn else { return SourceNews.forget() }
					if await !SourceNews.enable() {
						_sourceNews = false
						UIAlertController.showAlertWithOk(title: .localized("Notifications Are Off"), message: .localized("Allow notifications for Quill in the Settings app, then turn this on again."))
					}
				}
			}
			.onChange(of: _weeklySummary) { isOn in
				Task {
					guard isOn else { return WeeklySummary.schedule() }
					if await !WeeklySummary.enable() {
						_weeklySummary = false
						UIAlertController.showAlertWithOk(title: .localized("Notifications Are Off"), message: .localized("Allow notifications for Quill in the Settings app, then turn this on again."))
					}
				}
			}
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
	private var _setupValue: String {
		let left = SetupRules.remaining(in: _setup.steps)
		// The VPN is only known after the first check.
		guard _setup.hasChecked else { return "" }
		return left == 0 ? .localized("Done") : String(format: .localized("%lld left"), left)
	}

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
}
