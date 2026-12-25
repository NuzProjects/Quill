import CoreData
import NimbleExtensions
import NimbleViews
import SwiftUI
import UserNotifications

struct AutoRefreshView: View {
	@AppStorage(RefreshStore.enabledKey) private var _enabled = false
	@AppStorage(RefreshStore.leadDaysKey) private var _leadDays = RefreshRules.defaultLeadDays
	@AppStorage("Feather.installationMethod") private var _installationMethod = 0
	@ObservedObject private var _refresher = AutoRefresher.shared
	@ObservedObject private var _updater = QuillUpdater.shared
	// Redraws the list when apps are signed or deleted.
	@FetchRequest(entity: Signed.entity(), sortDescriptors: [NSSortDescriptor(keyPath: \Signed.date, ascending: false)], animation: .snappy)
	private var _signed: FetchedResults<Signed>
	@State private var _items: [AutoRefresher.Item] = []
	@State private var _included: Set<String> = []

	var body: some View {
		NBList(.localized("Auto-Refresh")) {
			Section {
				Toggle(.localized("Auto-Refresh"), systemImage: "arrow.clockwise", isOn: $_enabled)
				if _enabled {
					Picker(.localized("Refresh With"), systemImage: "calendar", selection: $_leadDays) {
						Text(.localized("1 Day Left")).tag(1)
						Text(.localized("2 Days Left")).tag(2)
						Text(.localized("3 Days Left")).tag(3)
					}
				}
			} footer: {
				Text(_installationMethod == 1
					? .localized("Quill re-signs and reinstalls apps before they expire, without a tap while your VPN (WireGuard or LocalDevVPN) is connected. iOS decides when Quill can run in the background, so you also get a reminder a day before.")
					: .localized("iOS asks before every install with the Server method, so Quill reminds you and refreshes apps when you open it. To refresh without a tap, switch Installation Method to idevice."))
			}

			if _enabled {
				NBSection(.localized("Apps")) {
					if !_items.contains(where: \.isQuill), let expiry = AutoRefresher.quillExpiry {
						Button {
							Task {
								if _updater.latest == nil { await _updater.check() }
								_updater.install()
							}
						} label: {
							_label("Quill", expiry: expiry, detail: .localized("Tap to reinstall"))
						}
						.disabled(_updater.isBusy)
					}
					ForEach(_items) { item in
						Toggle(isOn: Binding(
							get: { _included.contains(item.identifier) },
							set: { included in
								RefreshStore.setIncluded(included, item.identifier)
								_reload()
								_refresher.scheduleReminders()
							}
						)) {
							_label(item.name, expiry: item.installedExpiry)
						}
					}
					if _items.isEmpty {
						Text(.localized("Apps you sign show up here."))
							.foregroundStyle(.secondary)
					}
				} footer: {
					Text(.localized("Turn on the apps that are on your Home Screen. Apps you install from now on are turned on for you."))
				}

				Section {
					Button(.localized("Refresh Due Apps Now"), systemImage: "arrow.clockwise") {
						Task { await _refresher.refresh(.asked) }
					}
					.disabled(_refresher.isRunning || !_items.contains {
						_included.contains($0.identifier) && RefreshRules.isDue($0.installedExpiry, leadDays: _leadDays)
					})
				} footer: {
					Text(.localized("For a backup, open Shortcuts, create a daily automation and add Quill's Refresh Expiring Apps action. Your iPhone may ask you to unlock it first."))
				}
			}
		}
		.animation(.default, value: _enabled)
		.onAppear(perform: _reload)
		.onChange(of: _signed.count) { _ in _reload() }
		.onChange(of: _refresher.isRunning) { _ in _reload() }
		.onChange(of: _leadDays) { _ in _refresher.scheduleReminders() }
		.onChange(of: _enabled) { enabled in
			if enabled {
				UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
					Task { @MainActor in AutoRefresher.shared.scheduleReminders() }
				}
			} else {
				_refresher.scheduleReminders()
			}
			AutoRefresher.schedule()
		}
	}

	private func _reload() {
		_items = _refresher.items()
		_included = Set(_items.map(\.identifier).filter { RefreshStore.isIncluded($0) })
	}

	private func _label(_ name: String, expiry: Date, detail: String? = nil) -> some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(name)
				.foregroundStyle(.primary)
			Text(_expiryText(expiry) + (detail.map { " · " + $0 } ?? ""))
				.font(.footnote)
				.foregroundStyle(expiry < Date() ? .red : .secondary)
		}
	}

	private func _expiryText(_ expiry: Date) -> String {
		let date = expiry.formatted(date: .abbreviated, time: .shortened)
		return expiry < Date()
			? .localized("Expired %@", arguments: date)
			: .localized("Expires %@", arguments: date)
	}
}
