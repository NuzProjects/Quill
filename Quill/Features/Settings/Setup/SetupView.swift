import SwiftUI
import NimbleViews
import UIKit
import UserNotifications
import IDeviceSwift

/// One place showing what's set up and what's left.
struct SetupView: View {
	@ObservedObject var model: SetupModel
	@Environment(\.scenePhase) private var scenePhase
	@State private var _isGettingCertificate = false
	@State private var _isChoosingPairing = false
	@State private var _isPairing = false
	@State private var _isImportingPairing = false

	var body: some View {
		NBList(.localized("Setup")) {
			Section {
				ForEach(model.steps.filter(\.isRequired), id: \.kind) { _row($0) }
			} header: {
				Text(.localized("To Install Apps"))
			}

			let optional = model.steps.filter { !$0.isRequired }
			if !optional.isEmpty {
				Section {
					ForEach(optional, id: \.kind) { _row($0) }
				} header: {
					Text(.localized("Optional"))
				} footer: {
					if optional.contains(where: { $0.kind == .pairing }) {
						Text(.localized("Pairing and the VPN are for Built-in JIT, My iPhone and idevice installs."))
					}
				}
			}
		}
		.task { await model.refresh() }
		.onChange(of: scenePhase) { phase in
			if phase == .active { _refresh() }
		}
		.sheet(isPresented: $_isGettingCertificate, onDismiss: _refresh) {
			GetCertificateView()
				.presentationDetents([.medium, .large])
				.presentationDragIndicator(.visible)
		}
		.onDevicePairing(isPresented: $_isPairing, onFinish: _refresh)
		.sheet(isPresented: $_isImportingPairing, onDismiss: _refresh) {
			FileImporterRepresentableView(
				allowedContentTypes: [.xmlPropertyList, .plist, .mobiledevicepairing],
				onDocumentsPicked: { urls in
					guard let url = urls.first else { return }
					FR.movePairing(url)
					_refresh()
				}
			)
			.ignoresSafeArea()
		}
	}

	@ViewBuilder
	private func _row(_ step: SetupRules.Step) -> some View {
		switch step.kind {
		case .certificate:
			if model.state.certificate == nil {
				Button { _isGettingCertificate = true } label: { _tappable(step) }
			} else {
				NavigationLink { CertificatesView() } label: { _label(step) }
			}
		case .pairing:
			Button {
				if OnDevicePairing.isSupported {
					_isChoosingPairing = true
				} else {
					_isImportingPairing = true
				}
			} label: { _tappable(step) }
			// On the row itself, so the choices open next to it.
			.confirmationDialog(.localized("Pairing File"), isPresented: $_isChoosingPairing) {
				Button(.localized("Pair Without a Computer")) { _isPairing = true }
				Button(.localized("Import Pairing File")) { _isImportingPairing = true }
			}
		case .vpn:
			if VPNConnector.isLocalDevVPNInstalled, !LoopbackVPN.isEnabled {
				Button { UIApplication.open("localdevvpn://enable?scheme=feather") } label: { _tappable(step) }
			} else {
				NavigationLink { WireGuardSetupView() } label: { _label(step) }
			}
		case .notifications:
			Button { _allowNotifications() } label: { _tappable(step) }
		}
	}

	/// A button's row with the arrow a navigation row gets, so they all look the same.
	private func _tappable(_ step: SetupRules.Step) -> some View {
		HStack {
			_label(step)
			Spacer()
			Image(systemName: "chevron.right")
				.font(.footnote.weight(.semibold))
				.foregroundStyle(Color(uiColor: .tertiaryLabel))
		}
		.contentShape(Rectangle())
	}

	private func _label(_ step: SetupRules.Step) -> some View {
		HStack(spacing: 12) {
			Image(systemName: step.isDone ? "checkmark.circle.fill" : "circle")
				.font(.title3)
				.foregroundStyle(step.isDone ? Color.green : Color.secondary)
			VStack(alignment: .leading, spacing: 2) {
				Text(_title(step.kind))
					.foregroundStyle(Color.primary)
				Text(_detail(step))
					.font(.footnote)
					.foregroundStyle(Color.secondary)
			}
		}
		.accessibilityElement(children: .combine)
		.accessibilityValue(step.isDone ? Text(.localized("Done")) : Text(.localized("Not done")))
	}

	private func _title(_ kind: SetupRules.Kind) -> String {
		switch kind {
		case .certificate: return .localized("Certificate")
		case .pairing: return .localized("Pairing File")
		case .vpn: return .localized("VPN")
		case .notifications: return .localized("Notifications")
		}
	}

	private func _detail(_ step: SetupRules.Step) -> String {
		switch step.kind {
		case .certificate:
			switch model.state.certificate {
			case nil: return .localized("Add one to sign apps")
			case .expired: return .localized("Expired. Choose or add another")
			case .revoked: return .localized("Revoked. Choose or add another")
			default: return model.certificateName ?? .localized("Added")
			}
		case .pairing:
			return step.isDone ? .localized("Added") : .localized("Not paired yet")
		case .vpn:
			if model.state.isDeviceReachable { return .localized("Connected") }
			if model.state.isVPNOn {
				return model.hasChecked ? .localized("On. If something won't load, join Wi-Fi") : .localized("On")
			}
			guard model.hasChecked else { return .localized("Checking…") }
			return LoopbackVPN.isEnabled || VPNConnector.isLocalDevVPNInstalled
				? .localized("Off. Turn it on")
				: .localized("Set up WireGuard")
		case .notifications:
			return step.isDone ? .localized("On") : .localized("Get warned before your certificate expires")
		}
	}

	private func _refresh() {
		Task { await model.refresh() }
	}

	/// Asks the first time. After that only the Settings app can change the answer.
	private func _allowNotifications() {
		Task {
			let center = UNUserNotificationCenter.current()
			if await center.notificationSettings().authorizationStatus == .notDetermined {
				_ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
				CertificateExpiry.refresh()
				await model.refresh()
			} else {
				UIApplication.open(UIApplication.openSettingsURLString)
			}
		}
	}
}
