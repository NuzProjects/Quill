import SwiftUI
import NaturalLanguage

/// One searchable Settings page.
struct SettingsSearchItem: Identifiable {
	enum Destination: String {
		case certificates, certificateSync, appearance, appIcon, navigator
		case signingOptions, displayNames, identifiers, installation, updates, about, logs, data
	}

	let id: Destination
	let title: String
	let section: String
	let icon: String
	/// Plain words and phrases people might type to find this page.
	let keywords: [String]

	var haystack: String { ([title, section] + keywords).joined(separator: ", ") }
}

enum SettingsSearchCatalog {
	static let items: [SettingsSearchItem] = [
		.init(id: .certificates, title: .localized("All Certificates"), section: .localized("Certificates"), icon: "checkmark.seal",
			  keywords: ["certificate", "cert", "p12", "mobileprovision", "provisioning profile", "signing identity", "expire", "revoked", "apple developer", "add certificate"]),
		.init(id: .certificateSync, title: .localized("iCloud Sync"), section: .localized("Certificates"), icon: "icloud",
			  keywords: ["icloud", "sync", "backup certificates", "cloud", "devices"]),
		.init(id: .appearance, title: .localized("Theme & Sources"), section: .localized("Appearance"), icon: "paintbrush",
			  keywords: ["theme", "dark mode", "light mode", "appearance", "accent color", "tint", "colour", "store cell", "look", "style"]),
		.init(id: .appIcon, title: .localized("App Icon"), section: .localized("Appearance"), icon: "app.badge",
			  keywords: ["icon", "home screen icon", "alternate icon", "logo"]),
		.init(id: .navigator, title: .localized("Navigator"), section: .localized("Appearance"), icon: "dock.rectangle",
			  keywords: ["tab bar", "tabs", "navigation bar", "labels", "reorder", "hide tab", "dock"]),
		.init(id: .signingOptions, title: .localized("Default Signing Options"), section: .localized("Signing"), icon: "slider.horizontal.3",
			  keywords: ["sign", "default options", "entitlements", "inject", "dylib", "tweaks", "file sharing", "ipad", "bundle", "remove plugins", "app category", "minimum os"]),
		.init(id: .displayNames, title: .localized("Display Names"), section: .localized("Signing"), icon: "character.cursor.ibeam",
			  keywords: ["app name", "rename", "replace name", "display name rules"]),
		.init(id: .identifiers, title: .localized("Identifiers"), section: .localized("Signing"), icon: "person.text.rectangle",
			  keywords: ["bundle id", "bundle identifier", "replace identifier", "app id", "identifier rules"]),
		.init(id: .installation, title: .localized("Installation Method"), section: .localized("Installation"), icon: "arrow.down.app",
			  keywords: ["install", "idevice", "server", "localdevvpn", "vpn", "tunnel", "pairing", "ssl", "https", "local server", "install failed", "sideload", "sign right after opening", "auto vpn"]),
		.init(id: .data, title: .localized("Data"), section: .localized("Advanced"), icon: "externaldrive",
			  keywords: ["backup", "restore", "export", "import", "transfer", "reset", "delete everything", "erase", "clear", "open files", "storage", "encrypt", "wipe"]),
		.init(id: .logs, title: .localized("Developer Logs"), section: .localized("GitHub"), icon: "ladybug",
			  keywords: ["logs", "debug", "crash", "error", "report a bug", "diagnostics", "console"]),
		.init(id: .updates, title: .localized("Updates"), section: .localized("GitHub"), icon: "arrow.down.app",
			  keywords: ["update", "version", "new version", "upgrade", "beta", "release notes", "changelog", "what's new"]),
		.init(id: .about, title: .localized("About"), section: .localized("GitHub"), icon: "info.circle",
			  keywords: ["credits", "info", "licenses", "developer", "contributors", "support", "donate"]),
	]
}

/// On-device search: exact and prefix matches, typo tolerance, and Apple's NaturalLanguage
/// word embeddings so related words ("vpn" ~ "tunnel", "colour" ~ "theme") still find the page.
/// Nothing leaves the phone.
final class SettingsSearchEngine {
	static let shared = SettingsSearchEngine()

	private let _embedding = NLEmbedding.wordEmbedding(for: .english)
	private let _tokenizer = NLTokenizer(unit: .word)

	private func _tokens(_ text: String) -> [String] {
		_tokenizer.string = text.lowercased()
		var out: [String] = []
		_tokenizer.enumerateTokens(in: _tokenizer.string!.startIndex..<_tokenizer.string!.endIndex) { range, _ in
			out.append(String(_tokenizer.string![range]))
			return true
		}
		return out
	}

	func search(_ query: String, in items: [SettingsSearchItem]) -> [SettingsSearchItem] {
		let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
		guard !q.isEmpty else { return [] }
		let queryTokens = _tokens(q)
		let scored = items.map { ($0, _score(q, queryTokens, $0)) }
			.filter { $0.1 >= 0.5 }
			.sorted { $0.1 > $1.1 }
		return scored.map(\.0)
	}

	private func _score(_ q: String, _ queryTokens: [String], _ item: SettingsSearchItem) -> Double {
		let title = item.title.lowercased()
		var best = 0.0
		if title == q { return 10 }
		if title.hasPrefix(q) { best = max(best, 9) }
		if title.contains(q) { best = max(best, 8) }
		let phrases = (item.keywords + [item.section]).map { $0.lowercased() }
		for phrase in phrases {
			if phrase == q { best = max(best, 7) }
			else if phrase.hasPrefix(q) { best = max(best, 6) }
			else if phrase.contains(q) { best = max(best, 5) }
		}
		if best >= 5 { return best }

		// Per-word matching, with typo tolerance and semantic similarity.
		let docTokens = Set(_tokens(item.haystack))
		var total = 0.0
		for token in queryTokens where token.count > 1 {
			var tokenBest = 0.0
			for doc in docTokens {
				if doc == token { tokenBest = max(tokenBest, 1); continue }
				if doc.hasPrefix(token) { tokenBest = max(tokenBest, 0.9); continue }
				if token.count >= 4, Self._editDistance(token, doc) <= (token.count >= 7 ? 2 : 1) { tokenBest = max(tokenBest, 0.8); continue }
				if token.count >= 3, let embedding = _embedding, embedding.contains(token), embedding.contains(doc) {
					let distance = embedding.distance(between: token, and: doc)
					if distance < 1.0 { tokenBest = max(tokenBest, 1.0 - distance * 0.6) }
				}
			}
			total += tokenBest
		}
		let denominator = Double(max(queryTokens.filter { $0.count > 1 }.count, 1))
		return total / denominator * 4
	}

	private static func _editDistance(_ a: String, _ b: String) -> Int {
		let a = Array(a), b = Array(b)
		if abs(a.count - b.count) > 2 { return 3 }
		var prev = Array(0...b.count)
		for i in 1...max(a.count, 1) where !a.isEmpty {
			var cur = [i] + Array(repeating: 0, count: b.count)
			for j in 1...max(b.count, 1) where !b.isEmpty {
				cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
			}
			prev = cur
		}
		return prev[b.count]
	}
}

struct SettingsSearchResultsView: View {
	let query: String
	private var _results: [SettingsSearchItem] {
		SettingsSearchEngine.shared.search(query, in: SettingsSearchCatalog.items)
	}

	var body: some View {
		if _results.isEmpty {
			VStack(spacing: 6) {
				Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
				Text(.localized("No Results")).font(.headline)
				Text(String(format: .localized("No Settings match \"%@\"."), query))
					.font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
			}
			.frame(maxWidth: .infinity)
			.padding(.vertical, 24)
		} else {
			ForEach(_results) { item in
				NavigationLink(value: item.id) {
					Label {
						VStack(alignment: .leading, spacing: 2) {
							Text(item.title)
							Text(item.section)
								.font(.footnote)
								.foregroundStyle(.secondary)
						}
					} icon: {
						Image(systemName: item.icon)
					}
				}
			}
		}
	}
}

extension SettingsSearchItem.Destination {
	@ViewBuilder
	var view: some View {
		switch self {
		case .certificates: CertificatesView()
		case .certificateSync: CertificateSyncView()
		case .appearance: AppearanceView()
		case .appIcon: _SearchAppIconPage()
		case .navigator: NavigatorView()
		case .signingOptions: DefaultSigningOptionsView()
		case .displayNames: DisplayNameRulesView()
		case .identifiers: IdentifierRulesView()
		case .installation: InstallationSettingsView()
		case .updates: UpdatesView()
		case .about: AboutView()
		case .logs: DeveloperLogsView()
		case .data: DataTransferView()
		}
	}
}

private struct _SearchAppIconPage: View {
	@State private var _icon: String? = UIApplication.shared.alternateIconName
	var body: some View { AppIconView(currentIcon: $_icon) }
}
