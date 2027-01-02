import SwiftUI
import NimbleViews
import NimbleExtensions
import IDeviceSwift
import OSLog
import SafariServices

struct InstallPreviewView: View {
	@Environment(\.dismiss) var dismiss

	@AppStorage("Feather.useShareSheetForArchiving") private var _useShareSheet: Bool = false
	@AppStorage("Feather.installationMethod") private var _installationMethod: Int = 0
	@AppStorage("Feather.serverMethod") private var _serverMethod: Int = 1
	@State private var progressTask: Task<Void, Never>?
	@State private var _safari: SFSafariViewController?
	@State private var _lifetime = _Lifetime()

	var app: AppInfoPresentable
	@StateObject var viewModel: InstallerStatusViewModel
	@StateObject var installer: ServerInstaller

	@State var isSharing: Bool
	let forceShareSheet: Bool
	let inBackground: Bool
	let onClose: (() -> Void)?
	let onProgress: ((String, Double) -> Void)?

	init(app: AppInfoPresentable, isSharing: Bool = false, forceShareSheet: Bool = false, inBackground: Bool = false, onClose: (() -> Void)? = nil, onProgress: ((String, Double) -> Void)? = nil) {
		self.app = app
		self.isSharing = isSharing
		self.forceShareSheet = forceShareSheet
		self.inBackground = inBackground
		self.onClose = onClose
		self.onProgress = onProgress
		let viewModel = InstallerStatusViewModel(isIdevice: UserDefaults.standard.integer(forKey: "Feather.installationMethod") == 1)
		self._viewModel = StateObject(wrappedValue: viewModel)
		self._installer = StateObject(wrappedValue: ServerInstaller(app: app, viewModel: viewModel))
	}

	var body: some View {
		_content()
		.onReceive(viewModel.$status) { newStatus in
			switch newStatus {
			case .completed(.success): UINotificationFeedbackGenerator().notificationOccurred(.success)
			case .completed(.failure), .broken: UINotificationFeedbackGenerator().notificationOccurred(.error)
			default: break
			}
			_explainFailure(newStatus)
			if !isSharing, case .completed(.success) = newStatus { AutoClean.installed(app) }
			// Remembered for auto-refresh. Installing Quill closes it before it can report success.
			if !isSharing {
				switch newStatus {
				case .completed(.success): AutoRefresher.shared.recordInstalled(app)
				case .installing where app.identifier == Bundle.main.bundleIdentifier: AutoRefresher.shared.recordInstalled(app)
				default: break
				}
			}
			if _installationMethod == 0 {
				if case .ready = newStatus {
					if _serverMethod != 1 {
						let link = installer.iTunesLink
						UIApplication.shared.open(URL(string: link)!) { opened in
							DevLog.shared.log(opened ? .info : .error, "Fully Local install link \(opened ? "opened" : "failed to open"): \(link)", category: "Install")
						}
						DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
							guard _lifetime.isActive, case .ready = viewModel.status else { return }
							DevLog.shared.log(.warning, "iOS didn't request the install manifest from \(installer.plistEndpoint.absoluteString)", category: "Install")
							_offerSemiLocal(String.localized("iOS didn't start the install from Quill's local server."))
						}
					} else if _serverMethod == 1 {
						_openExternalInstallLink()
					}
				}

				if case .sendingPayload = newStatus, _serverMethod == 1 {
					_dismissSafari()
				}

				if case .installing = newStatus {
					if app.identifier == Bundle.main.bundleIdentifier {
						DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
							UIApplication.shared.suspend()
						}
					}
					if progressTask == nil {
						progressTask = startInstallProgressPolling(
							bundleID: app.identifier ?? "",
							viewModel: viewModel
						)
					}
				}

				switch newStatus {
				case .completed, .broken(_):
					progressTask?.cancel()
					progressTask = nil
					_dismissSafari()
					#if !targetEnvironment(macCatalyst)
					BackgroundAudioManager.shared.stop(for: .install(ObjectIdentifier(installer)))
					#endif
					if inBackground {
						let failed: Bool = { if case .broken = newStatus { return true }; return false }()
						DispatchQueue.main.asyncAfter(deadline: .now() + (failed ? 4 : 1.5)) { _close() }
					}
				default:
					break
				}
			}
		}
		.onReceive(viewModel.objectWillChange) { _ in
			guard let onProgress else { return }
			DispatchQueue.main.async { onProgress(viewModel.statusLabel, min(1, max(0, viewModel.overallProgress))) }
		}
		.onAppear(perform: _install)

		#if !targetEnvironment(macCatalyst)
		.onAppear {
			BackgroundAudioManager.shared.start(for: .install(ObjectIdentifier(installer)))
		}
		#endif

		.onDisappear {
			_lifetime.isActive = false
			progressTask?.cancel()
			progressTask = nil
			_dismissSafari()

			#if !targetEnvironment(macCatalyst)
			BackgroundAudioManager.shared.stop(for: .install(ObjectIdentifier(installer)))
			#endif
		}
	}

	/// Says in plain words why an install stopped, instead of leaving only a red icon.
	private func _explainFailure(_ status: InstallerStatusViewModel.InstallerStatus) {
		let error: Error
		switch status {
		case .broken(let failure): error = failure
		case .completed(.failure(let failure)): error = failure
		default: return
		}
		// iOS often asks for the payload twice, so the same failure arrives twice. Show it once.
		guard _lifetime.claimFailure() else { return }
		DevLog.shared.error(error, while: "Installing app", category: "Install")
		guard !inBackground else { return }
		let shown = InstallErrorExplainer.display(for: error, fallbackTitle: .localized("Install Failed"))
		_showFailure(shown)
	}

	/// The error itself, then, after the very first failed install only, a short checklist.
	private func _showFailure(_ shown: InstallErrorExplainer.Explanation, then: (() -> Void)? = nil) {
		let usesDeviceVPN = _installationMethod == 1
		UIAlertController.showAlertWithOk(title: shown.title, message: shown.message, action: {
			then?()
			guard FirstInstallChecklist.claim() else { return }
			// Give the error alert, and the install sheet if `then` closed it, time to go away.
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
				UIAlertController.showAlertWithOk(
					title: FirstInstallChecklist.title,
					message: FirstInstallChecklist.message(usesDeviceVPN: usesDeviceVPN)
				)
			}
		})
	}

	private func _close() {
		if let onClose { onClose() } else { dismiss() }
	}

	private func _openExternalInstallLink() {
		let link = installer.iTunesLinkExternal
		guard let url = URL(string: link) else { return _presentSafari() }
		let prompt = _PromptWatcher()
		UIApplication.shared.open(url) { opened in
			DevLog.shared.log(opened ? .info : .error, "Semi Local install link \(opened ? "opened" : "failed to open"), app served from \(installer.payloadEndpoint.host ?? "unknown")", category: "Install")
			if !opened { _presentSafari() }
		}
		DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
			defer { prompt.stop() }
			guard _lifetime.isActive, !prompt.appeared, case .ready = viewModel.status else { return }
			DevLog.shared.log(.warning, "iOS didn't show the Semi Local install prompt, showing the install page", category: "Install")
			_presentSafari()
		}
	}

	private func _presentSafari(attempt: Int = 0) {
		guard _lifetime.isActive, _safari == nil, case .ready = viewModel.status else { return }
		var candidate = UIApplication.shared.connectedScenes
			.compactMap { $0 as? UIWindowScene }
			.flatMap(\.windows)
			.first(where: \.isKeyWindow)?
			.rootViewController
		while let presented = candidate?.presentedViewController, !presented.isBeingDismissed { candidate = presented }
		guard let top = candidate, !(top is UIAlertController), !top.isBeingPresented, !top.isBeingDismissed else {
			if attempt < 40 {
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { _presentSafari(attempt: attempt + 1) }
			}
			return
		}
		let safari = SFSafariViewController(url: installer.pageEndpoint)
		safari.modalPresentationStyle = .pageSheet
		top.present(safari, animated: true)
		_safari = safari
	}

	private func _dismissSafari() {
		_safari?.dismiss(animated: true)
		_safari = nil
	}

	private func _offerSemiLocal(_ reason: String) {
		UIAlertController.showAlert(
			title: String.localized("Fully Local Couldn't Install"),
			message: reason + "\n\n" + String.localized("Switch the Server Type to Semi Local and install again?"),
			actions: [
				UIAlertAction(title: String.localized("Use Semi Local"), style: .default) { _ in
					_serverMethod = 1
					_close()
				},
				UIAlertAction(title: String.localized("Cancel"), style: .cancel) { _ in _close() }
			]
		)
	}

	@ViewBuilder
	private func _content() -> some View {
		if inBackground {
			Color.clear.frame(width: 1, height: 1).allowsHitTesting(false)
		} else {
			InstallStyleCard {
				InstallProgressView(app: app, viewModel: viewModel)
				_status()
				_button()
			}
		}
	}

	@ViewBuilder
	private func _status() -> some View {
		Label(viewModel.statusLabel, systemImage: viewModel.statusImage)
			.padding()
			.labelStyle(.titleAndIcon)
			.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
			.animation(.smooth, value: viewModel.statusImage)
	}

	@ViewBuilder
	private func _button() -> some View {
		ZStack {
			if viewModel.isCompleted {
				Button {
					UIApplication.openApp(with: app.identifier ?? "")
				} label: {
					NBButton("Open", systemImage: "", style: .text)
				}
				.padding()
				.compatTransition()
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
		.animation(.easeInOut(duration: 0.3), value: viewModel.isCompleted)
	}

	private func _install() {
		Task.detached {
			do {
				let handler = await ArchiveHandler(app: app, viewModel: viewModel)
				try await handler.move()

				let packageUrl = try await handler.archive()

				if await !isSharing {
					if await _installationMethod == 0 {
						if await _serverMethod == 2, !LocalCertificate.isTrusted {
							await MainActor.run {
								UIAlertController.showAlertWithOk(
									title: .localized("Certificate Not Trusted"),
									message: .localized("Make and trust the certificate in Settings → Installation → Server, or choose another Server Type."),
									action: { _close() }
								)
							}
							return
						}
						if await _serverMethod == 0, !ServerInstaller.isCertificateTrusted() {
							await MainActor.run {
								UIAlertController.showAlertWithOk(
									title: "SSL Certificate Expired",
									message: "Fully Local's SSL certificate has expired, so iOS won't install the app. Tap Update SSL Certificates in Settings → Installation → Server, or switch the Server Type to Semi Local.",
									action: { _close() }
								)
							}
							return
						}
						if await _serverMethod != 1 {
							let host = await installer.sni()
							let reachable = ServerInstaller.resolvesToThisDevice(host)
							DevLog.shared.log(reachable ? .info : .warning, "Fully Local address \(host) \(reachable ? "resolves to this device" : "doesn't resolve to this device")", category: "Install")
							if !reachable {
								await MainActor.run { _offerSemiLocal(String.localized("Your network or DNS is blocking the address Fully Local uses, so iOS can't reach Quill's install server.")) }
								return
							}
						}
						try await MainActor.run {
							if let startError = installer.startError { throw startError }
							installer.packageUrl = packageUrl
							viewModel.status = .ready
						}

						if case .installing = await viewModel.status {
							let task = await startInstallProgressPolling(
								bundleID: app.identifier ?? "",
								viewModel: viewModel
							)

							await MainActor.run {
								progressTask = task
							}
						}
					} else if await _installationMethod == 1 {
						try await VPNConnector.ensureConnected()
						let handler = await InstallationProxy(viewModel: viewModel)
						try await handler.install(at: packageUrl, suspend: app.identifier == Bundle.main.bundleIdentifier!)
					}
				} else {
					let showSheet = await _useShareSheet || forceShareSheet
					let package = try await handler.moveToArchive(packageUrl, shouldOpen: !showSheet)

					if !showSheet {
						await MainActor.run {
							dismiss()
						}
					} else {
						if let package {
							await MainActor.run {
								dismiss()
								UIActivityViewController.show(activityItems: [package])
							}
						}
					}
				}
			} catch {
				await progressTask?.cancel()
				let failure = await PairingHealth.diagnose(error)

				await MainActor.run {
					guard _lifetime.claimFailure() else { return }
					DevLog.shared.error(failure, while: "Installing app", category: "Install")
					if case JITError.pairingRefused = failure {
						_close()
						// Give the install sheet time to go away.
						DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { PairingHealth.offer() }
						return
					}
					let shown = InstallErrorExplainer.display(for: failure, fallbackTitle: .localized("Install"))
					_showFailure(shown) {
						HeartbeatManager.shared.start(true)
						_close()
					}
				}
			}
		}
	}

	private func startInstallProgressPolling(
		bundleID: String,
		viewModel: InstallerStatusViewModel
	) -> Task<Void, Never> {
		Task.detached(priority: .background) {
			var hasStarted = false

			while !Task.isCancelled {
				let rawProgress = await UIApplication.installProgress(for: bundleID) ?? 0.0

				if rawProgress > 0 {
					hasStarted = true
				}

				let progress = await hasStarted
					? _normalizeInstallProgress(rawProgress)
					: 0.0

				Logger.misc.info("Install progress for \(bundleID): \(progress)")

				await MainActor.run {
					viewModel.installProgress = progress
				}

				if hasStarted && rawProgress == 0 {
					await MainActor.run {
						viewModel.installProgress = 1.0
						viewModel.status = .completed(.success(()))
					}
					break
				}

				try? await Task.sleep(nanoseconds: 250_000_000)
			}
		}
	}

	private func _normalizeInstallProgress(_ rawProgress: Double) -> Double {
		min(1.0, max(0.0, (rawProgress - 0.6) / 0.3))
	}
}

private final class _PromptWatcher {
	private(set) var appeared = false
	private var token: NSObjectProtocol?

	init() {
		token = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
			self?.appeared = true
		}
	}

	func stop() {
		if let token { NotificationCenter.default.removeObserver(token) }
		token = nil
	}
}

private final class _Lifetime {
	var isActive = true
	private var _failureShown = false

	/// True the first time it's called, so one failed install shows one error.
	func claimFailure() -> Bool {
		guard !_failureShown else { return false }
		_failureShown = true
		return true
	}
}
