import SwiftUI
import UniformTypeIdentifiers
import NimbleViews
import IDeviceSwift

/// Settings > App Data: back up and restore the saves and files of installed apps.
struct AppDataView: View {
	@ObservedObject private var _model = AppBackupModel.shared
	@State private var _isImporting = false
	@State private var _picking: Picking?
	@State private var _confirming: Restore?
	/// Picked in the app list, and asked about once that sheet is gone.
	@State private var _picked: Restore?

	/// Why the app list is open.
	private enum Picking: Identifiable {
		case backUp
		case restore(AppDataBackup)

		var id: String {
			switch self {
			case .backUp: return "backUp"
			case .restore(let backup): return backup.id
			}
		}
	}

	private struct Restore {
		let backup: AppDataBackup
		let app: AppDataApp
	}

	var body: some View {
		NBList(.localized("App Data")) {
			Section {
				Button(.localized("Back Up an App"), systemImage: "square.and.arrow.up") { _picking = .backUp }
				Button(.localized("Import a Backup"), systemImage: "square.and.arrow.down") { _isImporting = true }
				if let status = _model.status {
					HStack(spacing: 10) {
						ProgressView()
						Text(status).foregroundStyle(.secondary)
					}
				}
			} footer: {
				Text(.localized("Keep game saves and files when you delete an app or switch phones. Apps signed with an Apple ID or a development certificate back up their documents and settings. Other apps only work if they were signed with iTunes File Sharing on, and then only their documents. Sign-ins stored in the keychain aren't included. Needs a pairing file and a VPN (WireGuard or LocalDevVPN), and Quill has to stay open while it works."))
			}

			if !_model.backups.isEmpty {
				NBSection(.localized("Backups")) {
					ForEach(_model.backups) { backup in
						_row(backup)
					}
				} footer: {
					Text(.localized("Backups are stored inside Quill and aren't encrypted. Save a copy somewhere else before you delete Quill."))
				}
			}
		}
		.disabled(_model.isBusy)
		.onAppear { _model.reload() }
		.fileImporter(isPresented: $_isImporting, allowedContentTypes: [.zip]) { result in
			switch result {
			case .success(let url): _model.importBackup(url)
			case .failure(let error): _model.message = error.localizedDescription
			}
		}
		.sheet(item: $_picking, onDismiss: {
			_confirming = _picked
			_picked = nil
		}) { picking in
			AppDataPickerView(model: _model, title: _pickerTitle(picking), preferred: _bundleID(picking)) { app in
				_picking = nil
				switch picking {
				case .backUp: _model.backUp(app)
				case .restore(let backup): _picked = Restore(backup: backup, app: app)
				}
			}
		}
		.alert(
			.localized("Restore This Backup?"),
			isPresented: Binding(get: { _confirming != nil }, set: { if !$0 { _confirming = nil } }),
			presenting: _confirming
		) { restore in
			Button(.localized("Restore"), role: .destructive) { _model.restore(restore.backup, into: restore.app) }
			Button(.localized("Cancel"), role: .cancel) {}
		} message: { restore in
			Text(String.localized("Files in %@ with the same names are replaced. Close that app first. For best results, restore right after installing it, before you open it.", arguments: restore.app.name))
		}
		.alert(
			.localized("App Data"),
			isPresented: Binding(get: { _model.message != nil }, set: { if !$0 { _model.message = nil } })
		) {
			Button(.localized("OK")) { _model.message = nil }
		} message: {
			Text(_model.message ?? "")
		}
	}

	private func _row(_ backup: AppDataBackup) -> some View {
		Menu {
			Button(.localized("Restore"), systemImage: "arrow.counterclockwise") { _picking = .restore(backup) }
			Button(.localized("Save a Copy"), systemImage: "square.and.arrow.up") {
				UIActivityViewController.show(activityItems: [backup.url])
			}
			Button(.localized("Delete"), systemImage: "trash", role: .destructive) { _model.delete(backup) }
		} label: {
			VStack(alignment: .leading, spacing: 2) {
				Text(backup.manifest.name)
					.foregroundStyle(.primary)
				Text("\(backup.manifest.date.formatted(date: .abbreviated, time: .shortened)) · \(ByteCountFormatter.string(fromByteCount: backup.manifest.byteCount, countStyle: .file))")
					.font(.footnote)
					.foregroundStyle(.secondary)
			}
			.frame(maxWidth: .infinity, alignment: .leading)
		}
		.swipeActions {
			Button(.localized("Delete"), systemImage: "trash", role: .destructive) { _model.delete(backup) }
		}
	}

	private func _pickerTitle(_ picking: Picking) -> String {
		switch picking {
		case .backUp: return .localized("Back Up an App")
		case .restore: return .localized("Restore Into")
		}
	}

	private func _bundleID(_ picking: Picking) -> String? {
		guard case .restore(let backup) = picking else { return nil }
		return backup.manifest.bundleID
	}
}

private struct AppDataPickerView: View {
	@ObservedObject var model: AppBackupModel
	let title: String
	/// The app a backup came from, listed first.
	let preferred: String?
	let select: (AppDataApp) -> Void

	@Environment(\.dismiss) private var _dismiss
	@State private var _isPairing = false
	@State private var _isImportingPairing = false

	var body: some View {
		NavigationStack {
			Group {
				if model.isLoadingApps {
					ProgressView()
				} else if let error = model.appsError {
					QuillEmptyState(title: .localized("Can't Read Your Apps"), systemImage: "exclamationmark.triangle", message: error) {
						if model.needsPairingAgain {
							Button(PairingHealth.actionTitle) {
								if OnDevicePairing.isSupported { _isPairing = true } else { _isImportingPairing = true }
							}
						}
						Button(.localized("Try Again")) { Task { await model.loadApps() } }
					}
				} else if model.apps.isEmpty {
					QuillEmptyState(title: .localized("No Apps"), systemImage: "square.dashed", message: .localized("None of your installed apps let their files be read.")) {
						EmptyView()
					}
				} else {
					List {
						if let preferred, let match = model.apps.first(where: { $0.bundleID == preferred }) {
							Section(.localized("This Backup's App")) { _row(match) }
						}
						Section {
							ForEach(model.apps.filter { $0.bundleID != preferred }) { _row($0) }
						}
					}
				}
			}
			.navigationTitle(title)
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button(.localized("Cancel")) { _dismiss() }
				}
			}
		}
		.task { await model.loadApps() }
		.onDevicePairing(isPresented: $_isPairing) { Task { await model.loadApps() } }
		.sheet(isPresented: $_isImportingPairing) {
			FileImporterRepresentableView(
				allowedContentTypes: [.xmlPropertyList, .plist, .mobiledevicepairing],
				onDocumentsPicked: { urls in
					guard let url = urls.first else { return }
					FR.movePairing(url)
					Task { await model.loadApps() }
				}
			)
			.ignoresSafeArea()
		}
	}

	private func _row(_ app: AppDataApp) -> some View {
		Button {
			select(app)
		} label: {
			VStack(alignment: .leading, spacing: 2) {
				Text(app.name)
					.foregroundStyle(.primary)
				Text(app.access == .full ? .localized("Documents and settings") : .localized("Documents only"))
					.font(.footnote)
					.foregroundStyle(.secondary)
			}
		}
	}
}
