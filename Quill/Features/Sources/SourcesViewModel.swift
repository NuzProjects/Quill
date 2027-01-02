import Foundation
import AltSourceKit
import SwiftUI
import CryptoKit

final class SourcesViewModel: ObservableObject {
	static let shared = SourcesViewModel()

	private static let cacheFolder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Sources", isDirectory: true)

	@Published private(set) var isFinished = true
	@Published var sources: [AltSource: ASRepository] = [:]
	private var _refreshedThisLaunch: Set<URL> = []
	/// The featured list in Add Source, kept here so it's already loaded when the sheet opens.
	@Published private(set) var featured: [URL: ASRepository] = [:]

	func fetchSources(_ sources: FetchedResults<AltSource>, refresh: Bool = false, batchSize: Int = 4) async {
		let sourcesArray = Array(sources)

		guard await MainActor.run(body: { self.isFinished }) else { return }

		await _showSaved(sourcesArray)

		let entries = await MainActor.run { sourcesArray.map { (source: $0, url: $0.sourceURL) } }
		let started: Bool = await MainActor.run {
			guard isFinished else { return false }
			if !refresh, entries.allSatisfy({ entry in entry.url.map { _refreshedThisLaunch.contains($0) } ?? true }) { return false }
			isFinished = false
			self.sources = self.sources.filter { sourcesArray.contains($0.key) }
			return true
		}
		guard started else { return }

		// Each source shows as soon as it arrives, and a slow one doesn't hold up the rest.
		await withTaskGroup(of: (Int, ASRepository?).self) { group in
			var next = 0
			func addNext() {
				while next < entries.count {
					let index = next
					next += 1
					guard let url = entries[index].url else { continue }
					group.addTask { (index, await Self._download(url)) }
					return
				}
			}
			for _ in 0..<max(batchSize, 1) { addNext() }
			for await (index, repository) in group {
				if let repository {
					await MainActor.run {
						self.sources[entries[index].source] = repository
						if let url = entries[index].url { _refreshedThisLaunch.insert(url) }
					}
				}
				addNext()
			}
		}

		await MainActor.run { isFinished = true }
	}

	/// Publishes saved copies of the featured sources first, then downloads the ones that
	/// have none, or every one with `refresh`.
	@MainActor
	func loadFeatured(_ urls: [URL], refresh: Bool = false) async {
		let unloaded = urls.filter { featured[$0] == nil }
		await withTaskGroup(of: (URL, ASRepository?).self) { group in
			for url in unloaded {
				group.addTask { (url, Self._savedRepository(url)) }
			}
			for await (url, repository) in group {
				if let repository, featured[url] == nil { featured[url] = repository }
			}
		}

		let targets = refresh ? urls : urls.filter { featured[$0] == nil }
		await withTaskGroup(of: (URL, ASRepository?).self) { group in
			for url in targets {
				group.addTask { (url, await Self._download(url)) }
			}
			for await (url, repository) in group {
				if let repository { featured[url] = repository }
			}
		}
	}

	/// Shows the copies saved last time while fresh ones download, decoding them side by side.
	private func _showSaved(_ sourcesArray: [AltSource]) async {
		let missing = await MainActor.run {
			sourcesArray.filter { self.sources[$0] == nil }.map { (source: $0, url: $0.sourceURL) }
		}
		guard !missing.isEmpty else { return }
		let saved = await withTaskGroup(of: (Int, ASRepository?).self, returning: [(Int, ASRepository)].self) { group in
			for (index, entry) in missing.enumerated() {
				guard let url = entry.url else { continue }
				group.addTask { (index, Self._savedRepository(url)) }
			}
			var results: [(Int, ASRepository)] = []
			for await (index, repository) in group {
				if let repository { results.append((index, repository)) }
			}
			return results
		}
		guard !saved.isEmpty else { return }
		await MainActor.run {
			var updated = self.sources
			for (index, repository) in saved where updated[missing[index].source] == nil {
				updated[missing[index].source] = repository
			}
			self.sources = updated
		}
	}

	private static func _download(_ url: URL) async -> ASRepository? {
		guard
			let (data, _) = try? await URLSession.shared.data(from: url),
			let repository = try? JSONDecoder().decode(ASRepository.self, from: data)
		else { return nil }
		try? FileManager.default.createDirectory(at: cacheFolder, withIntermediateDirectories: true)
		try? data.write(to: _cacheFile(for: url), options: .atomic)
		return repository
	}

	private static func _savedRepository(_ url: URL) -> ASRepository? {
		guard let data = try? Data(contentsOf: _cacheFile(for: url)) else { return nil }
		return try? JSONDecoder().decode(ASRepository.self, from: data)
	}

	private static func _cacheFile(for url: URL) -> URL {
		let name = SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
		return cacheFolder.appendingPathComponent("\(name).json")
	}
}
