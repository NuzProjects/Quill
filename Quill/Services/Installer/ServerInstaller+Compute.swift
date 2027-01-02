// Copyright © 2024 Lakr Aream. All Rights Reserved.
// ORIGINALLY LICENSED UNDER GPL-3.0, MODIFIED FOR USE FOR FEATHER

import Foundation
import UIKit.UIGraphicsImageRenderer

extension ServerInstaller {
	var plistEndpoint: URL { _endpoint("/\(id).plist", scheme: _scheme) }
	var payloadEndpoint: URL { _endpoint("/\(id).ipa", scheme: _scheme) }
	var pageEndpoint: URL { _endpoint("/install-\(id.uuidString)", scheme: _scheme) }
	var shareEndpoint: URL { _endpoint(sharePath, scheme: "http") }
	var displayImageSmallEndpoint: URL { _endpoint("/app57x57.png", scheme: "https") }
	var displayImageLargeEndpoint: URL { _endpoint("/app512x512.png", scheme: "https") }

	private var _scheme: String { getServerMethod() == 1 ? "http" : "https" }

	private func _endpoint(_ path: String, scheme: String) -> URL {
		var comps = URLComponents()
		comps.scheme = scheme
		comps.host = sni()
		comps.path = path
		comps.port = port
		return comps.url!
	}

	private var _bundleID: String { app.identifier ?? "unknown" }
	private var _bundleVersion: String { app.version ?? "1.0" }
	private var _title: String { app.name ?? "App" }

	var externalServerLink: String {
		var allowed = CharacterSet.urlQueryAllowed
		allowed.remove(charactersIn: "&=+#?")
		func encode(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
		let server = RemoteConfig.cached?.plistServer?.absoluteString ?? "https://quill.madebynuz.dev/genPlist"
		let baseUrl = "\(server)?bundleid=\(encode(_bundleID))&name=\(encode(_title))&version=\(encode(_bundleVersion))&fetchurl=\(encode(payloadEndpoint.absoluteString))"
		return baseUrl.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? baseUrl
	}

	var iTunesLink: String {
		_iTunesLink(with: plistEndpoint.absoluteString)
	}

	var iTunesLinkExternal: String {
		_iTunesLink(with: externalServerLink)
	}

	private func _iTunesLink(with url: String) -> String {
		return "itms-services://?action=download-manifest&url=\(url)"
	}

	var displayImageSmallData: Data {
		_createIcon(57)
	}

	var displayImageLargeData: Data {
		_createIcon(512)
	}

	private func _createIcon(_ r: CGFloat) -> Data {
		let renderer = UIGraphicsImageRenderer(size: .init(width: r, height: r))
		let image = renderer.image { ctx in
			UIColor.tintColor.setFill()
			ctx.fill(.init(x: 0, y: 0, width: r, height: r))
		}
		return image.pngData() ?? Data()
	}

	var html: String {
		"""
		<html style="background-color: black;">
		<script type="text/javascript">window.location="\(iTunesLinkExternal)"</script>
		</html>
		"""
	}

	var installManifest: [String: Any] {[
		"items": [[
			"assets": [
				[
					"kind": "software-package",
					"url": payloadEndpoint.absoluteString,
				],
				[
					"kind": "display-image",
					"url": displayImageSmallEndpoint.absoluteString,
				],
				[
					"kind": "full-size-image",
					"url": displayImageLargeEndpoint.absoluteString,
				],
			],
			"metadata": [
				"bundle-identifier": _bundleID,
				"bundle-version": _bundleVersion,
				"kind": "software",
				"title": _title,
			],
		],],
	]}

	var installManifestData: Data {
		(try? PropertyListSerialization.data(
			fromPropertyList: installManifest,
			format: .xml,
			options: .zero
		)) ?? .init()
	}
}
