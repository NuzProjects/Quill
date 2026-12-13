import SwiftUI
import UIKit
import UniformTypeIdentifiers
import NimbleExtensions
import NimbleJSON
import AltSourceKit

/// Offers to import an `.ipa` link or a source (repo JSON) link the user copied before opening Quill.
///
/// iOS can say whether the clipboard holds a web link without prompting. Only then does Quill read the link,
/// and the offer appears only when it is an IPA or a source, so ordinary copied links never trigger a pill.
@MainActor
final class ClipboardImport: ObservableObject {
	static let shared = ClipboardImport()
	private nonisolated static let lastChangeKey = "Quill.clipboardLastChangeCount"

	enum Kind: Equatable {
		case ipa
		case source
	}

	enum State: Equatable {
		case hidden
		case offering(Kind, URL)
		case notAnIPA
	}

	@Published private(set) var state: State = .hidden
	private var _isChecking = false
	private var _hideTask: Task<Void, Never>?
	private let _dataService = NBFetchService()

	/// Called when Quill comes to the foreground. Shows the pill when the clipboard changed since the last
	/// check and holds an IPA or source link.
	static func check() { shared._check() }

	private func _check() {
		guard !_isChecking else { return }
		let pasteboard = UIPasteboard.general
		let changeCount = pasteboard.changeCount
		guard changeCount != UserDefaults.standard.integer(forKey: Self.lastChangeKey), pasteboard.hasURLs || pasteboard.hasStrings else { return }

		_isChecking = true
		pasteboard.detectPatterns(for: [.probableWebURL]) { result in
			Task { @MainActor in
				self._isChecking = false
				UserDefaults.standard.set(changeCount, forKey: Self.lastChangeKey)
				guard case .success(let patterns) = result, patterns.contains(.probableWebURL) else { return }
				let strings = [UIPasteboard.general.url?.absoluteString, UIPasteboard.general.string].compactMap { $0 }
				guard let (kind, url) = strings.lazy.compactMap(Self.classify(_:)).first else { return }
				self._show(.offering(kind, url), for: 10)
			}
		}
	}

	/// Call right after Quill itself copies something, so the pill doesn't offer Quill's own link back.
	nonisolated static func markOwnCopy() {
		UserDefaults.standard.set(UIPasteboard.general.changeCount, forKey: lastChangeKey)
	}

	/// Imports what the pill offered.
	func accept() {
		guard case .offering(let kind, let url) = state else { return }
		dismiss()
		UINotificationFeedbackGenerator().notificationOccurred(.success)
		switch kind {
		case .ipa:
			_ = DownloadManager.shared.startDownload(from: url, id: "QuillManualDownload_\(UUID().uuidString)")
		case .source:
			_addSource(url)
		}
	}

	private func _addSource(_ url: URL) {
		_dataService.fetch(from: url) { (result: Result<ASRepository, Error>) in
			Task { @MainActor in
				switch result {
				case .success(let repository):
					Storage.shared.addSource(url, repository: repository) { _ in }
				case .failure:
					UINotificationFeedbackGenerator().notificationOccurred(.error)
				}
			}
		}
	}

	/// Used by the paste control: checks the text for an `.ipa`/`.tipa` link and downloads it.
	func paste(_ strings: [String]) {
		guard let url = strings.lazy.compactMap(Self.ipaURL(from:)).first else {
			UINotificationFeedbackGenerator().notificationOccurred(.warning)
			_show(.notAnIPA, for: 3)
			return
		}
		dismiss()
		UINotificationFeedbackGenerator().notificationOccurred(.success)
		_ = DownloadManager.shared.startDownload(from: url, id: "QuillManualDownload_\(UUID().uuidString)")
	}

	func dismiss() {
		_hideTask?.cancel()
		state = .hidden
	}

	private func _show(_ state: State, for seconds: Double) {
		_hideTask?.cancel()
		self.state = state
		_hideTask = Task { @MainActor [weak self] in
			try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
			guard !Task.isCancelled else { return }
			self?.state = .hidden
		}
	}

	/// Whether the text is an IPA link or a source (`.json`) link.
	nonisolated static func classify(_ text: String) -> (Kind, URL)? {
		if let url = ipaURL(from: text) { return (.ipa, url) }
		if let url = webURL(from: text), url.pathExtension.lowercased() == "json" { return (.source, url) }
		return nil
	}

	/// The link, if it points at an `.ipa` or `.tipa` file.
	nonisolated static func ipaURL(from text: String) -> URL? {
		guard let url = webURL(from: text), ["ipa", "tipa"].contains(url.pathExtension.lowercased()) else { return nil }
		return url
	}

	private nonisolated static func webURL(from text: String) -> URL? {
		guard
			let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
			let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http"
		else { return nil }
		return url
	}
}

/// The pill above the tab bar that offers to import a copied link.
struct ClipboardImportPill: View {
	@ObservedObject private var _clipboard = ClipboardImport.shared
	@Environment(\.accessibilityReduceMotion) private var _reduceMotion

	var body: some View {
		ZStack {
			if _clipboard.state != .hidden {
				_pill
					.padding(.top, 8)
					.transition(
						_reduceMotion
							? .opacity
							: .opacity.combined(with: .scale(scale: 0.9, anchor: .bottom)).combined(with: .offset(y: 8))
					)
			}
		}
		.animation(.spring(response: 0.45, dampingFraction: 0.82), value: _clipboard.state)
	}

	private var _pill: some View {
		HStack(spacing: 10) {
			switch _clipboard.state {
			case .notAnIPA:
				Label(.localized("That link isn't an IPA file"), systemImage: "exclamationmark.triangle.fill")
					.foregroundStyle(.orange)
			case .offering(let kind, _):
				Label(kind == .source ? .localized("Add copied source?") : .localized("Import copied link?"), systemImage: "doc.on.clipboard")
				Button(kind == .source ? .localized("Add") : .localized("Import")) {
					_clipboard.accept()
				}
				.buttonStyle(.borderedProminent)
				.buttonBorderShape(.capsule)
				.controlSize(.small)
				Button {
					_clipboard.dismiss()
				} label: {
					Image(systemName: "xmark")
						.font(.footnote.weight(.bold))
						.foregroundStyle(.secondary)
				}
				.accessibilityLabel(Text(.localized("Dismiss")))
			case .hidden:
				EmptyView()
			}
		}
		.font(.callout.weight(.semibold))
		.padding(.leading, 15)
		.padding(.trailing, _clipboard.state == .notAnIPA ? 15 : 10)
		.padding(.vertical, 8)
		.modifier(ClipboardGlassCapsule())
	}
}

private struct ClipboardGlassCapsule: ViewModifier {
	func body(content: Content) -> some View {
		if #available(iOS 26, *) {
			content.glassEffect(.regular.interactive(), in: Capsule())
		} else {
			content
				.background(.regularMaterial, in: Capsule())
				.overlay(Capsule().stroke(Color.primary.opacity(0.08)))
				.shadow(color: .black.opacity(0.08), radius: 8, y: 3)
		}
	}
}
