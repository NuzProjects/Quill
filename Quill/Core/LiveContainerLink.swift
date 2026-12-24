import Foundation

/// Builds the links that hand an app to LiveContainer. LiveContainer downloads the IPA from
/// Quill's own server on this device, then signs and installs it inside itself.
public enum LiveContainerLink {
	/// A file name that needs no escaping in a URL. LiveContainer saves the download under it.
	public static func fileName(for appName: String?) -> String {
		let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
		let cleaned = String((appName ?? "").map { allowed.contains($0) ? $0 : "-" })
			.split(separator: "-", omittingEmptySubsequences: true)
			.joined(separator: "-")
		return (cleaned.isEmpty ? "App" : String(cleaned.prefix(60))) + ".ipa"
	}

	public static func installURL(downloading ipa: URL) -> URL? {
		var components = URLComponents()
		components.scheme = "livecontainer"
		components.host = "install"
		components.queryItems = [URLQueryItem(name: "url", value: ipa.absoluteString)]
		return components.url
	}
}
