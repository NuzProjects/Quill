import SwiftUI
import NimbleViews
import IDeviceSwift

/// Settings → Built-in JIT: the installed apps JIT can be turned on for.
struct JITView: View {
	@ObservedObject private var _jit = JITManager.shared
	@State private var _apps: [JITApp] = []
	@State private var _isLoading = false
	@State private var _loadError: String?
	@State private var _needsPairingAgain = false
	@State private var _failure: String?
	@State private var _isImportingPairing = false
	@State private var _isPairing = false

	var body: some View {
		NBList(.localized("Built-in JIT")) {
			if !JITAvailability.isSupported {
				Section {} footer: {
					Text(JITError.unsupported.localizedDescription)
				}
			} else {
				if let app = _jit.activeApp {
					Section {
						HStack(spacing: 12) {
							ProgressView()
							VStack(alignment: .leading) {
								Text(app.name)
								Text(_status)
									.font(.footnote)
									.foregroundStyle(.secondary)
							}
						}
						if _jit.phase == .waiting {
							Button(.localized("Close App and Stop"), systemImage: "xmark.circle", role: .destructive) {
								_jit.stop()
							}
						}
					}
				}

				NBSection(.localized("Apps")) {
					ForEach(_apps) { app in
						Button {
							_enable(app)
						} label: {
							HStack {
								Text(app.name)
									.foregroundStyle(.primary)
								Spacer()
								Image(systemName: "bolt")
									.foregroundStyle(.tint)
							}
						}
						.disabled(_jit.isBusy)
					}

					if _isLoading {
						ProgressView()
							.frame(maxWidth: .infinity)
					} else if let _loadError {
						Text(_loadError)
							.foregroundStyle(.secondary)
						if _needsPairingAgain {
							Button(PairingHealth.actionTitle, systemImage: "iphone") {
								if OnDevicePairing.isSupported { _isPairing = true } else { _isImportingPairing = true }
							}
						}
						Button(.localized("Try Again"), systemImage: "arrow.clockwise") {
							Task { await _load() }
						}
					} else if _apps.isEmpty {
						Text(.localized("No apps found. Apps show up here when they're signed with an Apple ID or development certificate."))
							.foregroundStyle(.secondary)
					}
				} footer: {
					Text(.localized("Tap an app and Quill opens it with JIT on. JIT lasts until the app is closed. On iOS 26 and later, the app also has to support it."))
				}

				NBSection(.localized("Setup")) {
					if OnDevicePairing.isSupported {
						Button(.localized("Pair Without a Computer"), systemImage: "iphone") {
							_isPairing = true
						}
					}
					Button(.localized("Import Pairing File"), systemImage: "square.and.arrow.down") {
						_isImportingPairing = true
					}
					DeviceVPNButton()
				} footer: {
					Text(.localized("Built-in JIT needs a pairing file and a VPN (WireGuard or LocalDevVPN), the same as idevice installs, with Developer Mode on. The first use after a restart downloads and mounts Apple's developer disk image."))
				}
			}
		}
		.task { if JITAvailability.isSupported { await _load() } }
		.refreshable { await _load() }
		.onDevicePairing(isPresented: $_isPairing) { Task { await _load() } }
		.sheet(isPresented: $_isImportingPairing) {
			FileImporterRepresentableView(
				allowedContentTypes: [.xmlPropertyList, .plist, .mobiledevicepairing],
				onDocumentsPicked: { urls in
					guard let url = urls.first else { return }
					FR.movePairing(url)
					Task { await _load() }
				}
			)
			.ignoresSafeArea()
		}
		.alert(.localized("Couldn't Enable JIT"), isPresented: Binding(get: { _failure != nil }, set: { if !$0 { _failure = nil } })) {
			Button(.localized("OK"), role: .cancel) {}
		} message: {
			Text(_failure ?? "")
		}
	}

	private var _status: String {
		switch _jit.phase {
		case .idle, .connecting: return .localized("Connecting…")
		case .downloading: return .localized("Downloading the developer disk image…")
		case .mounting: return .localized("Mounting the developer disk image…")
		case .opening: return .localized("Opening the app…")
		case .waiting: return .localized("JIT is attached. It finishes when the app has what it needs.")
		}
	}

	private func _load() async {
		guard !_isLoading else { return }
		_isLoading = true
		defer { _isLoading = false }
		do {
			_apps = try await _jit.apps()
			_loadError = nil
			_needsPairingAgain = false
		} catch {
			_loadError = error.localizedDescription
			if case JITError.pairingRefused = error { _needsPairingAgain = true } else { _needsPairingAgain = false }
		}
	}

	private func _enable(_ app: JITApp) {
		Task {
			do {
				try await _jit.enable(app)
			} catch JITError.pairingRefused {
				PairingHealth.offer()
			} catch {
				_failure = error.localizedDescription
			}
		}
	}
}
