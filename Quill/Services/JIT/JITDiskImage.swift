import Foundation

/// Apple's developer disk image, which the debug server lives in. It's downloaded once
/// (from the same public mirror StikDebug uses) and mounted again after each restart.
enum JITDiskImage {
	/// iOS 26.4 changed how the image is installed, and it needs two more files.
	static var usesCryptex: Bool {
		if #available(iOS 26.4, *) { return true }
		return false
	}

	static var directory: URL {
		FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
			.appendingPathComponent(usesCryptex ? "JIT/DiskImageCryptex" : "JIT/DiskImage", isDirectory: true)
	}

	static func file(_ name: String) -> URL { directory.appendingPathComponent(name) }

	private static var fileNames: [String] {
		let base = ["BuildManifest.plist", "Image.dmg", "Image.dmg.trustcache"]
		return usesCryptex ? base + ["Image.dmg.cryptex_info", "Image.dmg.root_hash"] : base
	}

	static func downloadIfNeeded() async throws {
		let folder = usesCryptex ? "Xcode_iOS_DDI_Cryptex" : "Xcode_iOS_DDI_Personalized"
		let base = "https://github.com/doronz88/DeveloperDiskImage/raw/refs/heads/main/PersonalizedImages/\(folder)/"

		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
		for name in fileNames where !FileManager.default.fileExists(atPath: file(name).path) {
			let (temporary, response) = try await URLSession.shared.download(from: URL(string: base + name)!)
			guard (response as? HTTPURLResponse)?.statusCode == 200 else {
				throw JITError.diskImage("Couldn't download \(name). Check your internet connection and try again.")
			}
			try FileManager.default.moveItem(at: temporary, to: file(name))
		}
	}

	/// Drops the cached files, so a bad or outdated image is downloaded again.
	static func remove() {
		try? FileManager.default.removeItem(at: directory)
	}
}
