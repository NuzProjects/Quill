import AltSourceKit
import NimbleViews
import SwiftUI

/// What a source says an app can do, in plain words.
struct SourceAppPermissionsView: View {
	let permissions: ASRepository.AppPermissions

	/// Matched in order against the lowercased key, so the first hit wins.
	private static let _knownPrivacy: [(match: String, icon: String, title: String, detail: String)] = [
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

	private static let _knownEntitlements: [(match: String, icon: String, title: String, detail: String)] = [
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

	private struct Row {
		let icon: String
		let title: String
		let detail: String
	}

	private static func _privacy(_ key: String, reason: String?) -> Row {
		let lowered = key.lowercased()
		guard let known = _knownPrivacy.first(where: { lowered.contains($0.match) }) else {
			return Row(icon: "hand.raised", title: key, detail: reason ?? "Asks for this permission.")
		}
		return Row(icon: known.icon, title: known.title, detail: reason?.isEmpty == false ? reason! : known.detail)
	}

	private static func _entitlement(_ name: String) -> Row {
		let lowered = name.lowercased()
		guard let known = _knownEntitlements.first(where: { lowered.contains($0.match) }) else {
			return Row(icon: "checkmark.shield", title: name, detail: "Extra capability the app asks iOS for.")
		}
		return Row(icon: known.icon, title: known.title, detail: known.detail)
	}

	var body: some View {
		let rows = (permissions.privacy ?? []).map { Self._privacy($0.name, reason: $0.usageDescription) }
			+ (permissions.entitlements ?? []).map { Self._entitlement($0.name) }
		NBSection(.localized("App Permissions")) {
			if rows.isEmpty {
				Text(.localized("This app doesn't list any permissions."))
					.font(.subheadline)
					.foregroundStyle(Color(uiColor: .secondaryLabel))
			} else {
				VStack(spacing: 0) {
					ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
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
}
