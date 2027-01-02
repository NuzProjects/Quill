import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins
import NimbleExtensions
import NimbleViews
import IDeviceSwift

/// Shows a QR code that installs a signed app on a second device over Wi-Fi. Nothing is uploaded.
struct OtherDeviceInstallView: View {
	@Environment(\.dismiss) private var dismiss

	var app: AppInfoPresentable
	@StateObject private var viewModel: InstallerStatusViewModel
	@StateObject private var installer: ServerInstaller

	@State private var _code: UIImage?
	@State private var _problem: String?

	init(app: AppInfoPresentable) {
		self.app = app
		let viewModel = InstallerStatusViewModel(isIdevice: false)
		self._viewModel = StateObject(wrappedValue: viewModel)
		self._installer = StateObject(wrappedValue: ServerInstaller(app: app, viewModel: viewModel, forAnotherDevice: true))
	}

	var body: some View {
		NavigationStack {
			ScrollView {
				VStack(spacing: 18) {
					_codeArea()

					Text(_statusText)
						.font(.headline)
						.multilineTextAlignment(.center)

					VStack(alignment: .leading, spacing: 12) {
						Label(.localized("Scan with the other device's Camera. Both devices need the same Wi-Fi."), systemImage: "wifi")
						Label(.localized("Keep this screen open until the app has downloaded."), systemImage: "iphone")
						Label(_coverageText, systemImage: "checkmark.seal")
						if let warning = _certificateWarning {
							Label(warning, systemImage: "exclamationmark.triangle")
								.foregroundStyle(.orange)
						}
					}
					.font(.subheadline)
					.foregroundStyle(.secondary)
					.frame(maxWidth: .infinity, alignment: .leading)
				}
				.padding(24)
			}
			.nbSoftTopEdge()
			.navigationTitle(app.name ?? .localized("Unknown"))
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .confirmationAction) {
					Button(.localized("Done")) { dismiss() }
				}
			}
		}
		.task { await _prepare() }
		.onAppear {
			UIApplication.shared.isIdleTimerDisabled = true
			#if !targetEnvironment(macCatalyst)
			BackgroundAudioManager.shared.start(for: .install(ObjectIdentifier(installer)))
			#endif
		}
		.onDisappear {
			UIApplication.shared.isIdleTimerDisabled = false
			#if !targetEnvironment(macCatalyst)
			BackgroundAudioManager.shared.stop(for: .install(ObjectIdentifier(installer)))
			#endif
		}
	}

	@ViewBuilder
	private func _codeArea() -> some View {
		if let _code {
			Image(uiImage: _code)
				.interpolation(.none)
				.resizable()
				.scaledToFit()
				.padding(16)
				.background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
				.frame(maxWidth: 280)
				.accessibilityLabel(.localized("QR code to install on another device"))
		} else {
			ZStack {
				if _problem == nil {
					ProgressView()
				} else {
					Image(systemName: "exclamationmark.triangle")
						.font(.largeTitle)
						.foregroundStyle(.secondary)
				}
			}
			.frame(width: 280, height: 280)
		}
	}

	private var _statusText: String {
		if let _problem { return _problem }
		if _code == nil { return .localized("Packaging") }
		switch viewModel.status {
		case .sendingPayload: return .localized("Sending to the other device…")
		case .installing, .completed: return .localized("Sent. Finish installing on the other device.")
		case .broken: return .localized("The download stopped. Scan the code again.")
		default: return .localized("Ready to scan")
		}
	}

	private var _profile: Certificate? {
		let embedded = Storage.shared.getAppDirectory(for: app)?.appendingPathComponent("embedded.mobileprovision")
		if let embedded, let decoded = CertificateReader(embedded).decoded { return decoded }
		return Storage.shared.getCertificate(from: app).flatMap { Storage.shared.getProvisionFileDecoded(for: $0) }
	}

	private var _coverageText: String {
		let profile = _profile
		switch DeviceShare.coverage(hasProfile: profile != nil, provisionsAllDevices: profile?.ProvisionsAllDevices, devices: profile?.ProvisionedDevices) {
		case .anyDevice:
			return .localized("This certificate covers any device. The other device may need to trust it in Settings → General → VPN & Device Management.")
		case .listed(let count):
			return String(format: .localized("It installs only on devices in this certificate's profile (%lld listed). The other device's UDID has to be one of them, and it may need Developer Mode on."), Int64(count))
		case .noDevices:
			return .localized("This certificate's profile lists no devices, so iOS will likely refuse to install it on another device.")
		case .unknown:
			return .localized("Quill can't read this app's profile, so it can't tell whether it will install on another device.")
		}
	}

	private var _certificateWarning: String? {
		guard let certificate = Storage.shared.getCertificate(from: app) else { return nil }
		if certificate.revoked { return .localized("This certificate has been revoked. Re-sign the app first.") }
		if let expiration = certificate.expiration, expiration < Date() {
			return .localized("This certificate has expired. Re-sign the app first.")
		}
		return nil
	}

	@MainActor
	private func _prepare() async {
		guard _code == nil else { return }
		guard ServerInstaller.getLocalAddress() != nil else {
			_problem = .localized("Connect to Wi-Fi, then try again.")
			return
		}
		do {
			let handler = ArchiveHandler(app: app, viewModel: viewModel)
			try await handler.move()
			let package = try await handler.archive()
			if let startError = installer.startError { throw startError }
			installer.packageUrl = package
			viewModel.status = .ready
			_code = Self._qrCode(installer.shareEndpoint.absoluteString)
			DevLog.shared.log(.info, "Sharing an app with another device at \(installer.shareEndpoint.host ?? "unknown")", category: "Install")
		} catch {
			DevLog.shared.error(error, while: "Preparing an app for another device", category: "Install")
			_problem = error.localizedDescription
		}
	}

	private static func _qrCode(_ text: String) -> UIImage? {
		let filter = CIFilter.qrCodeGenerator()
		filter.message = Data(text.utf8)
		filter.correctionLevel = "M"
		guard
			let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
			let image = CIContext().createCGImage(output, from: output.extent)
		else { return nil }
		return UIImage(cgImage: image)
	}
}
