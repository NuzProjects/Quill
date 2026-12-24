import SwiftUI
import UniformTypeIdentifiers
import NimbleViews

struct DataTransferView: View {
	@State private var busy = false
	@State private var picker: TransferPicker.Kind?
	@State private var exportFolder: URL?
	@State private var message: String?
	@AppStorage("Quill.encryptBackups") private var encrypt = true
	@State private var passwordPrompt: PasswordPrompt?
	@State private var password = ""
	@State private var confirmation = ""

	enum PasswordPrompt: Identifiable {
		case export(includeApps: Bool)
		case restore(URL)
		var id: String {
			switch self {
			case .export(let apps): return "export-\(apps)"
			case .restore(let url): return "restore-\(url.path)"
			}
		}
	}

	var body: some View {
		NBList(.localized("Data")) {
			Section {
				Button("Back Up Everything", systemImage: "square.and.arrow.up") { start(includeApps: true) }
				Button("Back Up Without Apps", systemImage: "square.and.arrow.up.on.square") { start(includeApps: false) }
				Button("Restore Backup", systemImage: "square.and.arrow.down") { picker = .import }
			} footer: { Text("Everything includes your apps, certificates, sources and settings. Without Apps keeps only certificates, sources, settings and custom app icons, so the backup stays small. Restoring adds to what's already here.") }
			Section {
				Toggle("Protect with a Password", systemImage: "lock", isOn: $encrypt)
			} footer: {
				Text("Backups hold your certificates and their passwords. With this on, the backup is one encrypted file (AES-256) that can only be restored with the password you choose. Quill can't recover a forgotten password.")
			}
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
			if busy { ProgressView("Transferring…") }

			ResetView()
		}
		.disabled(busy)
		.sheet(item: $picker) { kind in
			TransferPicker(kind: kind, exportFolder: exportFolder) { url in
				picker = nil
				if kind == .export, let exportFolder {
					// Both kinds hold certificates, so neither stays in the temporary folder.
					let isEncrypted = exportFolder.pathExtension == BackupCrypto.fileExtension
					try? FileManager.default.removeItem(at: isEncrypted ? exportFolder.deletingLastPathComponent() : exportFolder)
				}
				guard kind == .import, let url else { return }
				if BackupCrypto.isEncryptedBackup(url) || url.pathExtension == BackupCrypto.fileExtension {
					askPassword(.restore(url))
					return
				}
				run { try await FeatherTransfer.restore(url) }
			}
		}
		.alert(passwordTitle, isPresented: Binding(get: { passwordPrompt != nil }, set: { if !$0 { passwordPrompt = nil } })) {
			SecureField("Password", text: $password)
			if case .some(.export) = passwordPrompt {
				SecureField("Confirm Password", text: $confirmation)
			}
			Button("Cancel", role: .cancel) { passwordPrompt = nil }
			Button("Continue") { submitPassword() }
		} message: {
			if case .some(.export) = passwordPrompt {
				Text("Use at least 8 characters. You'll need this password to restore the backup.")
			} else {
				Text("Enter the password you set when you made this backup.")
			}
		}
		.alert("Backup & Transfer", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") { message = nil } } message: { Text(message ?? "") }
	}

	private var passwordTitle: String {
		if case .some(.restore) = passwordPrompt { return "Unlock Backup" }
		return "Set a Backup Password"
	}

	private func start(includeApps: Bool) {
		if encrypt { askPassword(.export(includeApps: includeApps)) } else { export(includeApps: includeApps, password: nil) }
	}

	private func askPassword(_ prompt: PasswordPrompt) {
		password = ""
		confirmation = ""
		passwordPrompt = prompt
	}

	private func submitPassword() {
		guard let prompt = passwordPrompt else { return }
		passwordPrompt = nil
		let entered = password
		password = ""
		switch prompt {
		case .export(let includeApps):
			guard entered.count >= 8 else { message = "Use a password with at least 8 characters."; return }
			guard entered == confirmation else { message = "The passwords didn't match. Try again."; return }
			confirmation = ""
			export(includeApps: includeApps, password: entered)
		case .restore(let url):
			run { try await FeatherTransfer.restoreEncrypted(url, password: entered) }
		}
	}

	private func run(_ restore: @escaping () async throws -> Int) {
		Task {
			busy = true; defer { busy = false }
			do {
				let count = try await restore()
				message = "Restored \(count) items. Close and reopen Quill to load the restored settings."
			} catch { message = error.localizedDescription }
		}
	}

	private func export(includeApps: Bool, password: String?) {
		Task {
			busy = true; defer { busy = false }
			do {
				if let password {
					exportFolder = try await FeatherTransfer.exportEncrypted(includeApps: includeApps, password: password)
				} else {
					exportFolder = try await FeatherTransfer.export(includeApps: includeApps)
				}
				picker = .export
			}
			catch { message = error.localizedDescription }
		}
	}
}

private struct TransferPicker: UIViewControllerRepresentable {
	enum Kind: String, Identifiable { case `import`, export; var id: String { rawValue } }
	let kind: Kind
	let exportFolder: URL?
	let completion: (URL?) -> Void
	func makeCoordinator() -> Coordinator { Coordinator(completion) }
	func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
		let picker: UIDocumentPickerViewController
		if kind == .export, let exportFolder { picker = UIDocumentPickerViewController(forExporting: [exportFolder], asCopy: true) }
		else { picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder, UTType(filenameExtension: BackupCrypto.fileExtension) ?? .data, .data], asCopy: false) }
		picker.delegate = context.coordinator
		picker.allowsMultipleSelection = false
		return picker
	}
	func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
	final class Coordinator: NSObject, UIDocumentPickerDelegate {
		let completion: (URL?) -> Void
		init(_ completion: @escaping (URL?) -> Void) { self.completion = completion }
		func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { completion(urls.first) }
		func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { completion(nil) }
	}
}
