import Foundation
import UIKit.UIApplication
import Zip
import SwiftUI
import IDeviceSwift

final class ArchiveHandler: NSObject {
	@ObservedObject var viewModel: InstallerStatusViewModel

	private let _fileManager = FileManager.default
	private let _uuid = UUID().uuidString
	private var _payloadUrl: URL?

	private var _app: AppInfoPresentable
	private let _uniqueWorkDir: URL

	init(app: AppInfoPresentable, viewModel: InstallerStatusViewModel) {
		self.viewModel = viewModel
		self._app = app
		self._uniqueWorkDir = _fileManager.temporaryDirectory
			.appendingPathComponent("QuillInstall_\(_uuid)", isDirectory: true)

		super.init()
	}

	func move() async throws {
		guard let appUrl = Storage.shared.getAppDirectory(for: _app) else {
			throw SigningFileHandlerError.appNotFound
		}

		let payloadUrl = _uniqueWorkDir.appendingPathComponent("Payload")
		let movedAppURL = payloadUrl.appendingPathComponent(appUrl.lastPathComponent)

		try _fileManager.createDirectoryIfNeeded(at: payloadUrl)

		try _fileManager.copyItem(at: appUrl, to: movedAppURL)
		_payloadUrl = payloadUrl
	}

	func archive() async throws -> URL {
		return try await Task.detached(priority: .userInitiated) { [self] in
			guard let payloadUrl = await self._payloadUrl else {
				throw SigningFileHandlerError.appNotFound
			}

			let zipUrl = self._uniqueWorkDir.appendingPathComponent("Archive.zip")
			let ipaUrl = self._uniqueWorkDir.appendingPathComponent("Archive.ipa")

			// The library reports every file, which floods the main thread on big apps.
			var throttle = ProgressThrottle()
			try await Zip.zipFiles(
				paths: [payloadUrl],
				zipFilePath: zipUrl,
				password: nil,
				compression: ZipCompression.allCases[ArchiveHandler.getCompressionLevel()],
				progress: { progress in
					guard throttle.shouldReport(progress) else { return }
					Task { @MainActor in
						self.viewModel.packageProgress = progress
					}
				})

			try FileManager.default.moveItem(at: zipUrl, to: ipaUrl)
			return ipaUrl
		}.value
	}

	func moveToArchive(_ package: URL, shouldOpen: Bool = false) async throws -> URL? {
		func safe(_ text: String?, _ fallback: String) -> String {
			let cleaned = (text ?? fallback).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
			return cleaned.isEmpty ? fallback : cleaned
		}
		let appendingString = "\(safe(_app.name, "App"))_\(safe(_app.version, "1.0"))_\(Int(Date().timeIntervalSince1970)).ipa"
		let dest = _fileManager.archives.appendingPathComponent(appendingString)

		try _fileManager.createDirectoryIfNeeded(at: _fileManager.archives)
		try _fileManager.moveItem(at: package, to: dest)

		if shouldOpen, let url = FileManager.default.archives.toSharedDocumentsURL() {
			await MainActor.run {
				UIApplication.open(url)
			}
		}

		return dest
	}

	static func getCompressionLevel() -> Int {
		UserDefaults.standard.integer(forKey: "Feather.compressionLevel")
	}
}
