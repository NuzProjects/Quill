import UIKit
import UniformTypeIdentifiers

/// "Quill" in the share sheet: takes a link to an IPA (or an itms-services install link)
/// from Safari, Discord, Messages or any other app and hands it to Quill to sign and install.
final class ShareViewController: UIViewController {
	private let _stack = UIStackView()
	private let _icon = UIImageView()
	private let _title = UILabel()
	private let _detail = UILabel()
	private let _button = UIButton(type: .system)

	override func viewDidLoad() {
		super.viewDidLoad()
		view.backgroundColor = .systemBackground
		_buildLayout()
		_show(title: NSLocalizedString("Sending to Quill…", comment: ""), detail: nil, symbol: "arrow.down.app", done: false)
		Task { await _handle() }
	}

	private func _handle() async {
		guard let url = await _sharedURL() else {
			_show(
				title: NSLocalizedString("No Link Found", comment: ""),
				detail: NSLocalizedString("Share a link to an .ipa file, or an install link, to send it to Quill.", comment: ""),
				symbol: "link.badge.plus",
				done: true
			)
			return
		}

		ShareInbox.put(url)
		var components = URLComponents()
		components.scheme = "quill"
		components.host = "share"
		components.queryItems = [URLQueryItem(name: "url", value: url.absoluteString)]
		if let deepLink = components.url, _openContainingApp(deepLink) {
			try? await Task.sleep(nanoseconds: 300_000_000)
			extensionContext?.completeRequest(returningItems: nil)
			return
		}
		// iOS didn't let the extension open Quill, so the link waits until Quill is opened.
		_show(
			title: NSLocalizedString("Sent to Quill", comment: ""),
			detail: NSLocalizedString("Open Quill in the next 15 minutes and it will offer to install this app.", comment: ""),
			symbol: "checkmark.circle.fill",
			done: true
		)
	}

	/// The first web link in what was shared: a URL item, or a link inside shared text.
	private func _sharedURL() async -> URL? {
		let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
		for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
			if let item = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil), let url = item as? URL, !url.isFileURL, Self._isUsable(url) {
				return url
			}
		}
		for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
			if let item = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil), let text = item as? String, let url = Self._firstLink(in: text) {
				return url
			}
		}
		return nil
	}

	private static func _isUsable(_ url: URL) -> Bool {
		guard let scheme = url.scheme?.lowercased() else { return false }
		return scheme == "https" || scheme == "http" || scheme == "itms-services"
	}

	private static func _firstLink(in text: String) -> URL? {
		guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
		let range = NSRange(text.startIndex..., in: text)
		return detector.matches(in: text, range: range).compactMap(\.url).first(where: _isUsable)
	}

	/// Share extensions can't call UIApplication's open API directly, so find the application
	/// in the responder chain and call open(_:options:completionHandler:) by its selector.
	private func _openContainingApp(_ url: URL) -> Bool {
		let selector = NSSelectorFromString("openURL:options:completionHandler:")
		var responder: UIResponder? = self
		while let current = responder {
			if current.isKind(of: UIApplication.self), current.responds(to: selector), let implementation = current.method(for: selector) {
				typealias OpenURL = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
				let open = unsafeBitCast(implementation, to: OpenURL.self)
				open(current, selector, url as NSURL, NSDictionary(), nil)
				return true
			}
			responder = current.next
		}
		return false
	}

	// MARK: Layout

	private func _buildLayout() {
		_stack.axis = .vertical
		_stack.alignment = .center
		_stack.spacing = 12
		_stack.translatesAutoresizingMaskIntoConstraints = false
		_icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 44, weight: .semibold)
		_icon.tintColor = .tintColor
		_title.font = .preferredFont(forTextStyle: .headline)
		_title.textAlignment = .center
		_title.numberOfLines = 0
		_detail.font = .preferredFont(forTextStyle: .subheadline)
		_detail.textColor = .secondaryLabel
		_detail.textAlignment = .center
		_detail.numberOfLines = 0
		_button.setTitle(NSLocalizedString("Done", comment: ""), for: .normal)
		_button.titleLabel?.font = .preferredFont(forTextStyle: .headline)
		_button.addAction(UIAction { [weak self] _ in self?.extensionContext?.completeRequest(returningItems: nil) }, for: .touchUpInside)
		([_icon, _title, _detail, _button] as [UIView]).forEach(_stack.addArrangedSubview)
		view.addSubview(_stack)
		NSLayoutConstraint.activate([
			_stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
			_stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor, constant: 16),
			_stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor, constant: -16)
		])
	}

	private func _show(title: String, detail: String?, symbol: String, done: Bool) {
		_icon.image = UIImage(systemName: symbol)
		_title.text = title
		_detail.text = detail
		_detail.isHidden = detail == nil
		_button.isHidden = !done
	}
}
