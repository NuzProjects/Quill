import SwiftUI
import WebKit
import Zip

/// Runs a seller's order page and imports the certificate files downloaded from it.
@MainActor
final class SellerImportModel: NSObject, ObservableObject {
	@Published private(set) var key: URL?
	@Published private(set) var profile: URL?
	@Published var password = ""
	@Published private(set) var message: String?
	@Published private(set) var canGoBack = false
	@Published private(set) var imported = false
	@Published private(set) var isLoading = false
	@Published private(set) var progress = 0.0

	let webView: WKWebView

	private let _work = FileManager.default.temporaryDirectory.appendingPathComponent("QuillSeller-" + UUID().uuidString, isDirectory: true)
	private var _noted: [String] = []
	/// A zip that wouldn't open, kept so it can be retried with the typed password.
	@Published private(set) var lockedZip: URL?
	private var _downloads: [ObjectIdentifier: URL] = [:]
	private var _isImporting = false
	private var _observations: [NSKeyValueObservation] = []

	override init() {
		webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
		super.init()
		webView.navigationDelegate = self
		webView.uiDelegate = self
		webView.allowsBackForwardNavigationGestures = true
		_observations = [
			webView.observe(\.canGoBack) { [weak self] view, _ in
				Task { @MainActor in self?.canGoBack = view.canGoBack }
			},
			webView.observe(\.isLoading) { [weak self] view, _ in
				Task { @MainActor in self?.isLoading = view.isLoading }
			},
			webView.observe(\.estimatedProgress) { [weak self] view, _ in
				Task { @MainActor in self?.progress = view.estimatedProgress }
			}
		]
	}

	func load(_ url: URL) {
		webView.load(URLRequest(url: url))
	}

	func cleanUp() {
		webView.stopLoading()
		try? FileManager.default.removeItem(at: _work)
	}

	// MARK: Files

	private func _folder() throws -> URL {
		let folder = _work.appendingPathComponent(UUID().uuidString, isDirectory: true)
		try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		return folder
	}

	private func _receive(_ file: URL) async {
		switch _kind(of: file) {
		case .key, .profile:
			_take([file])
		case .note:
			_read(note: file)
		case .zip:
			await _open(zip: file)
		case .other:
			message = .localized("That file isn't a certificate. Download the .p12, the .mobileprovision, or the zip that has both.")
			return
		}
		_importIfReady()
	}

	private func _kind(of file: URL) -> SellerFiles.Kind {
		let data = (try? Data(contentsOf: file, options: .mappedIfSafe)) ?? Data()
		return SellerFiles.kind(name: file.lastPathComponent, data: data)
	}

	private func _read(note: URL) {
		guard let text = try? String(contentsOf: note, encoding: .utf8) else { return }
		_noted = SellerFiles.passwords(in: text) + _noted
	}

	private func _open(zip: URL) async {
		lockedZip = nil
		message = .localized("Opening the download…")
		do {
			var source = zip
			if source.pathExtension.lowercased() != "zip" {
				source = try _folder().appendingPathComponent("download.zip")
				try FileManager.default.copyItem(at: zip, to: source)
			}
			let destination = try _folder()
			let typed = password.isEmpty ? nil : password
			try await Task.detached(priority: .userInitiated) { [source] in
				try Zip.unzipFile(source, destination: destination, overwrite: true, password: typed)
			}.value
			let files = (FileManager.default.enumerator(at: destination, includingPropertiesForKeys: [.isRegularFileKey])?.allObjects as? [URL] ?? [])
				.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
				.filter { !$0.path.contains("__MACOSX") && !$0.lastPathComponent.hasPrefix(".") }
			var found: [URL] = []
			for file in files {
				switch _kind(of: file) {
				case .key, .profile: found.append(file)
				case .note: _read(note: file)
				default: break
				}
			}
			message = found.isEmpty ? .localized("That zip has no certificate files in it.") : nil
			_take(found)
		} catch {
			lockedZip = zip
			message = .localized("The zip couldn't be opened. If it has a password, type it below and tap Import.")
		}
	}

	private func _take(_ files: [URL]) {
		let pair = SellerFiles.pair(
			keys: files.filter { _kind(of: $0) == .key },
			profiles: files.filter { _kind(of: $0) == .profile }
		)
		if let found = pair.key { key = _named(found, as: "p12") }
		if let found = pair.profile { profile = _named(found, as: "mobileprovision") }
		if pair.key != nil || pair.profile != nil { message = nil }
	}

	/// The rest of the app finds certificate files by extension.
	private func _named(_ file: URL, as type: String) -> URL {
		guard file.pathExtension.lowercased() != type else { return file }
		guard let renamed = try? _folder().appendingPathComponent("certificate").appendingPathExtension(type),
			  (try? FileManager.default.copyItem(at: file, to: renamed)) != nil else { return file }
		return renamed
	}

	// MARK: Import

	func importTapped() {
		if let lockedZip {
			Task {
				await _open(zip: lockedZip)
				_importIfReady()
			}
		} else {
			_importIfReady()
		}
	}

	private func _importIfReady() {
		guard let key, let profile else {
			if message == nil, key != nil || profile != nil {
				message = key == nil
					? .localized("Got the provisioning file. Now download the certificate (.p12).")
					: .localized("Got the certificate. Now download the provisioning file (.mobileprovision).")
			}
			return
		}
		guard !_isImporting, !imported else { return }

		let candidates = (password.isEmpty ? [] : [password]) + _noted + [""]
		guard let match = candidates.first(where: { FR.checkPasswordForCertificate(for: key, with: $0, using: profile) }) else {
			message = password.isEmpty
				? .localized("Type the password from your order, then tap Import.")
				: .localized("That password didn't work. Check your order and try again.")
			return
		}

		_isImporting = true
		FR.handleCertificateFiles(p12URL: key, provisionURL: profile, p12Password: match) { [weak self] error in
			guard let self else { return }
			self._isImporting = false
			if let error {
				self.message = error.localizedDescription
			} else {
				self.imported = true
			}
		}
	}
}

// MARK: - Web view

extension SellerImportModel: WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
	private static let fileTypes: Set<String> = ["p12", "pfx", "mobileprovision", "zip"]

	func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
		guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else { return .cancel }
		if navigationAction.shouldPerformDownload { return .download }
		if ["https", "http"].contains(scheme) {
			return Self.fileTypes.contains(url.pathExtension.lowercased()) ? .download : .allow
		}
		if ["about", "blob", "data"].contains(scheme) { return .allow }
		// Support links such as mail or chat apps.
		if navigationAction.navigationType == .linkActivated, ["mailto", "tg", "discord"].contains(scheme) {
			await UIApplication.shared.open(url)
		}
		return .cancel
	}

	func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
		let disposition = (navigationResponse.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition") ?? ""
		if disposition.lowercased().hasPrefix("attachment") || !navigationResponse.canShowMIMEType { return .download }
		return .allow
	}

	func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
		download.delegate = self
	}

	func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
		download.delegate = self
	}

	func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
		let error = error as NSError
		// A page that was replaced, or a link that turned into a download, isn't a failure.
		if error.code == NSURLErrorCancelled || (error.domain == "WebKitErrorDomain" && error.code == 102) { return }
		message = .localized("The page didn't load. Check the address and your connection.")
	}

	/// Links that ask for a new tab open here instead.
	func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
		if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
		return nil
	}

	func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
		let name = (suggestedFilename as NSString).lastPathComponent
		guard let destination = try? _folder().appendingPathComponent(name.isEmpty ? "download" : name) else { return nil }
		_downloads[ObjectIdentifier(download)] = destination
		return destination
	}

	func downloadDidFinish(_ download: WKDownload) {
		guard let file = _downloads.removeValue(forKey: ObjectIdentifier(download)) else { return }
		Task { await _receive(file) }
	}

	func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
		_downloads[ObjectIdentifier(download)] = nil
		message = .localized("The download failed. Please try again.")
		DevLog.shared.error(error, while: "Downloading from a seller", category: "Certificates")
	}
}
