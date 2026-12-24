import CryptoKit
import Foundation
import SWCompression

/// A place tweaks come from: an APT repository (the kind Cydia and Sileo use) or
/// a GitHub repository with .deb or .dylib files in its releases.
struct TweakSource: Codable, Identifiable, Hashable {
	enum Kind: String, Codable { case apt, github }
	let kind: Kind
	let address: URL
	var id: String { address.absoluteString }
	var name: String {
		switch kind {
		case .github: address.pathComponents.suffix(2).joined(separator: "/")
		case .apt: (address.host ?? "") + address.path
		}
	}
}

@MainActor
final class TweakSources: ObservableObject {
	static let shared = TweakSources()
	private static let _key = "Quill.tweakSources"

	enum Failure: LocalizedError {
		case address, notFound, tooBig, checksum, download(Int)
		var errorDescription: String? {
			switch self {
			case .address: .localized("Enter a repository address, like repo.example.com, or a GitHub link.")
			case .notFound: .localized("Quill couldn't find any tweaks there.")
			case .tooBig: .localized("That repository's package list is too large to load.")
			case .checksum: .localized("The download didn't match the repository's checksum, so it wasn't saved.")
			case .download(let code): String(format: .localized("The download failed (error %ld)."), code)
			}
		}
	}

	@Published private(set) var sources: [TweakSource] = []
	/// What each source offered the last time it was loaded.
	@Published private(set) var packages: [String: [TweakPackage]] = [:]
	@Published private(set) var busy: Set<String> = []

	private init() { reload() }

	func reload() {
		sources = (UserDefaults.standard.data(forKey: Self._key).flatMap { try? JSONDecoder().decode([TweakSource].self, from: $0) }) ?? []
	}

	private func _save() {
		if let data = try? JSONEncoder().encode(sources) { UserDefaults.standard.set(data, forKey: Self._key) }
	}

	/// Adds a source after checking it has tweaks.
	func add(_ input: String) async throws {
		let source: TweakSource
		if input.lowercased().contains("github.com") || (!input.contains(".") && input.contains("/")) {
			let repository = try GitHubRepository(input)
			source = TweakSource(kind: .github, address: repository.webURL)
		} else {
			guard let url = TweakRules.repositoryURL(input) else { throw Failure.address }
			source = TweakSource(kind: .apt, address: url)
		}
		guard !sources.contains(where: { $0.id.lowercased() == source.id.lowercased() }) else { return }
		try await load(source)
		sources.append(source)
		_save()
	}

	func remove(_ source: TweakSource) {
		sources.removeAll { $0 == source }
		packages[source.id] = nil
		_save()
	}

	func load(_ source: TweakSource) async throws {
		let list: [TweakPackage]
		switch source.kind {
		case .github:
			let repository = try GitHubRepository(source.address.absoluteString)
			list = GitHubTweaks.packages(try await _releases(repository))
		case .apt:
			list = try await _index(source.address)
		}
		guard !list.isEmpty else { throw Failure.notFound }
		packages[source.id] = list
	}

	private func _request(_ url: URL) -> URLRequest {
		var request = URLRequest(url: url)
		request.timeoutInterval = 30
		request.setValue("MadeByNuz-Quill", forHTTPHeaderField: "User-Agent")
		return request
	}

	private func _releases(_ repository: GitHubRepository) async throws -> [GitHubRelease] {
		var request = _request(URL(string: "https://api.github.com/repos/\(repository.slug)/releases?per_page=30")!)
		request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
		let (data, response) = try await GitHubRetry.perform { try await URLSession.shared.data(for: request) }
		let code = (response as? HTTPURLResponse)?.statusCode ?? 0
		guard code == 200 else { throw ReleaseError.requestFailed(code) }
		return try JSONDecoder().decode([GitHubRelease].self, from: data)
	}

	private func _index(_ base: URL) async throws -> [TweakPackage] {
		for name in ["Packages.bz2", "Packages.gz", "Packages.xz", "Packages"] {
			let (data, response) = try await URLSession.shared.data(for: _request(base.appendingPathComponent(name)))
			guard (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
			guard data.count <= 15_000_000 else { throw Failure.tooBig }
			let list = await Task.detached(priority: .userInitiated) { () -> [TweakPackage]? in
				let plain: Data?
				switch (name as NSString).pathExtension {
				case "bz2": plain = try? BZip2.decompress(data: data)
				case "gz": plain = try? GzipArchive.unarchive(archive: data)
				case "xz": plain = try? XZArchive.unarchive(archive: data)
				default: plain = data
				}
				return plain.map { APTIndex.packages(String(decoding: $0, as: UTF8.self), base: base) }
			}.value
			if let list, !list.isEmpty { return list }
		}
		throw Failure.notFound
	}

	/// Downloads a tweak and keeps it with the saved tweaks.
	func download(_ package: TweakPackage, from source: TweakSource) async throws {
		let key = source.id + "|" + package.id
		guard !busy.contains(key) else { return }
		busy.insert(key); defer { busy.remove(key) }

		let (temporary, response) = try await URLSession.shared.download(for: _request(package.url))
		let code = (response as? HTTPURLResponse)?.statusCode ?? 0
		let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
		try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		defer { try? FileManager.default.removeItem(at: folder) }
		guard code == 200 else { throw Failure.download(code) }
		// The name comes from the source, so only its last part is used.
		let name = (package.fileName as NSString).lastPathComponent
		guard TweakRules.isTweak(name) else { throw Failure.notFound }
		let file = folder.appendingPathComponent(name)
		try FileManager.default.moveItem(at: temporary, to: file)

		if let expected = package.sha256 {
			let actual = try await Task.detached(priority: .userInitiated) {
				SHA256.hash(data: try Data(contentsOf: file, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
			}.value
			guard actual == expected else { throw Failure.checksum }
		}
		try TweakFiles.save(file, name: package.name, version: package.version, sourceID: source.id, packageID: package.id)
	}

	/// The newer version of a saved tweak, if its source has one. Call `load` first.
	func update(for tweak: SavedTweak) -> (TweakPackage, TweakSource)? {
		guard let source = sources.first(where: { $0.id == tweak.sourceID }),
			  let package = packages[source.id]?.first(where: { $0.id == tweak.packageID }),
			  let version = tweak.version,
			  TweakRules.compare(package.version, version) == .orderedDescending
		else { return nil }
		return (package, source)
	}
}
