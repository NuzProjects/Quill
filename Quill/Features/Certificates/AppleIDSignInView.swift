import SwiftUI
import NimbleViews

struct AppleIDSignInView: View {
	var onFinish: () -> Void

	@State private var _appleID = ""
	@State private var _password = ""
	@State private var _udid = AppleIDAccount.knownUDID?.value ?? ""
	@State private var _udidSource = AppleIDAccount.knownUDID?.source
	@State private var _isWorking = false
	@State private var _isFindingUDID = false

	private var _trimmedAppleID: String { _appleID.trimmingCharacters(in: .whitespacesAndNewlines) }
	private var _trimmedUDID: String { _udid.trimmingCharacters(in: .whitespacesAndNewlines) }

	private var _canSignIn: Bool {
		!_isWorking && !_trimmedAppleID.isEmpty && !_password.isEmpty && _trimmedUDID.count >= 24
	}

	var body: some View {
		Form {
			Section {
				_field("envelope") {
					TextField(.localized("Email or Phone Number"), text: $_appleID)
						.textContentType(.username)
						.keyboardType(.emailAddress)
						.textInputAutocapitalization(.never)
						.autocorrectionDisabled()
				}
				_field("lock") {
					SecureField(.localized("Password"), text: $_password)
						.textContentType(.password)
				}
				_field("iphone") {
					TextField(.localized("UDID"), text: $_udid)
						.textInputAutocapitalization(.characters)
						.autocorrectionDisabled()
				}
			} footer: {
				VStack(alignment: .leading, spacing: 10) {
					if _udidSource == nil {
						Button {
							_isFindingUDID = true
						} label: {
							Label(.localized("Find My UDID"), systemImage: "wand.and.stars")
								.font(.subheadline.weight(.semibold))
						}
						.buttonStyle(.bordered)
						.buttonBorderShape(.capsule)
						.controlSize(.small)
						.tint(.accentColor)
						Text(.localized("Tap Find My UDID, allow the download, then in Settings tap Profile Downloaded and Install. Nothing stays installed."))
					}
					Text(.localized("Your password goes only to Apple and stays in this device's Keychain. The sign-in helper server never sees it."))
				}
			}

			Section {
				Button {
					_signIn()
				} label: {
					HStack(spacing: 8) {
						if _isWorking {
							ProgressView()
								.controlSize(.small)
								.tint(.white)
						}
						Text(.localized("Sign In"))
							.font(.headline)
					}
					.foregroundStyle(_canSignIn || _isWorking ? Color.white : Color(uiColor: .tertiaryLabel))
					.frame(maxWidth: .infinity)
					.frame(height: 50)
					.background(_buttonShape.fill(_canSignIn || _isWorking ? Color.accentColor : Color(uiColor: .tertiarySystemFill)))
					.contentShape(_buttonShape)
				}
				.buttonStyle(.plain)
				.disabled(!_canSignIn)
				.transaction { $0.animation = nil }
				.listRowBackground(Color.clear)
				.listRowInsets(EdgeInsets())
			}
		}
		.interactiveDismissDisabled(_isWorking)
		.onReceive(NotificationCenter.default.publisher(for: AppleIDAccount.detectedUDIDNotification)) { note in
			if let udid = note.object as? String {
				_udid = udid
				_udidSource = .profile
				_isFindingUDID = false
			}
		}
		.sheet(isPresented: $_isFindingUDID) {
			SafariRepresentableView(url: AppleIDAccount.udidProfileURL)
				.ignoresSafeArea()
				.onAppear { AppleIDAccount.expectDetectedUDID() }
		}
	}

	private var _buttonShape: some Shape {
		RoundedRectangle(cornerRadius: 25, style: .continuous)
	}

	private func _field<Content: View>(_ icon: String, @ViewBuilder content: () -> Content) -> some View {
		HStack(spacing: 12) {
			Image(systemName: icon)
				.foregroundStyle(Color.accentColor)
				.frame(width: 24)
			content()
		}
	}

	private func _signIn() {
		let appleID = _trimmedAppleID
		let password = _password
		let udid = _trimmedUDID
		_isWorking = true
		Task {
			do {
				try await AppleIDAccount.signIn(
					appleID: appleID,
					password: password,
					udid: udid,
					code: { bySMS in
						await AppleIDCodePrompt.ask(appleID: appleID, bySMS: bySMS)
					},
					confirmRevoke: { count in
						await AppleIDCodePrompt.confirmRevoke(count: count)
					}
				)
				await MainActor.run {
					_isWorking = false
					UINotificationFeedbackGenerator().notificationOccurred(.success)
					onFinish()
				}
			} catch {
				await MainActor.run {
					_isWorking = false
					UINotificationFeedbackGenerator().notificationOccurred(.error)
					UIAlertController.showAlertWithOk(
						title: .localized("Couldn't Sign In"),
						message: error.localizedDescription
					)
				}
			}
		}
	}
}

extension AppleIDCodePrompt {
	@MainActor
	static func confirmRevoke(count: Int) async -> Bool {
		await withCheckedContinuation { continuation in
			let alert = UIAlertController(
				title: .localized("Replace Certificate?"),
				message: String(format: .localized("This Apple ID already has %lld development certificates and free accounts can't make more. Quill can revoke them to make its own, but apps signed with them, for example by AltStore or Sideloadly, will stop opening."), count),
				preferredStyle: .alert
			)
			alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel) { _ in
				continuation.resume(returning: false)
			})
			alert.addAction(UIAlertAction(title: .localized("Revoke and Continue"), style: .destructive) { _ in
				continuation.resume(returning: true)
			})
			guard let presenter = UIApplication.topViewController() else {
				continuation.resume(returning: false)
				return
			}
			presenter.present(alert, animated: true)
		}
	}
}
