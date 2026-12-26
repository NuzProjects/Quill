import SwiftUI
import WebKit
import NimbleViews

struct SellerImportView: View {
	private struct Seller: Identifiable {
		let name: String
		let url: URL
		var id: URL { url }
	}

	private static let sellers: [Seller] = [
		Seller(name: "KravaSign", url: URL(string: "https://www.kravasign.com/check-order")!),
		Seller(name: "DxSign", url: URL(string: "https://dxsign.cc/manage")!)
	]

	@Environment(\.dismiss) private var dismiss
	@StateObject private var _model = SellerImportModel()
	@State private var _page: URL?
	@State private var _address = ""
	@State private var _detent: PresentationDetent = .medium

	var onImport: () -> Void

	var body: some View {
		NBNavigationView(.localized("From Your Seller"), displayMode: .inline) {
			Group {
				if _page == nil {
					_picker
				} else {
					SellerWebView(webView: _model.webView)
						.overlay(alignment: .top) { _loading }
						.safeAreaInset(edge: .bottom, spacing: 0) { _status }
				}
			}
			.toolbar {
				NBToolbarButton(role: .close)

				if _page != nil {
					ToolbarItemGroup(placement: .navigationBarTrailing) {
						Button {
							_goBack()
						} label: {
							Image(systemName: "chevron.left")
						}
						.accessibilityLabel(Text(.localized("Back")))

						Button {
							_model.webView.reload()
						} label: {
							Image(systemName: "arrow.clockwise")
						}
						.accessibilityLabel(Text(.localized("Reload")))
					}
				}
			}
		}
		// Half height to pick a seller, like the identifier sheet; full height for their page.
		.presentationDetents(_page == nil ? [.medium, .large] : [.large], selection: $_detent)
		.interactiveDismissDisabled(_page != nil)
		.onReceive(_model.$imported) { done in
			guard done else { return }
			onImport()
			dismiss()
		}
		.onDisappear { _model.cleanUp() }
	}

	private var _picker: some View {
		Form {
			Section {
				ForEach(Self.sellers) { seller in
					Button {
						_open(seller.url)
					} label: {
						HStack {
							VStack(alignment: .leading, spacing: 2) {
								Text(seller.name)
									.foregroundStyle(.primary)
								Text(seller.url.host?.replacingOccurrences(of: "www.", with: "") ?? "")
									.font(.caption)
									.foregroundStyle(.secondary)
							}
							Spacer()
							Image(systemName: "chevron.right")
								.font(.footnote.weight(.semibold))
								.foregroundStyle(.tertiary)
						}
						.contentShape(Rectangle())
					}
					.buttonStyle(.plain)
				}
			} footer: {
				Text(.localized("Open your order and download your certificate. Quill imports it for you."))
			}

			Section {
				HStack {
					TextField(.localized("Another seller's website"), text: $_address)
						.keyboardType(.URL)
						.textContentType(.URL)
						.textInputAutocapitalization(.never)
						.autocorrectionDisabled()
						.submitLabel(.go)
						.onSubmit(_openAddress)
					if SellerFiles.address(_address) != nil {
						Button(action: _openAddress) {
							Image(systemName: "arrow.right.circle.fill")
								.font(.title3)
						}
						.buttonStyle(.plain)
						.foregroundStyle(.tint)
						.accessibilityLabel(Text(.localized("Open")))
					}
				}
			} footer: {
				Text(.localized("Sellers are independent and not part of Quill."))
			}
		}
	}

	@ViewBuilder
	private var _loading: some View {
		if _model.isLoading {
			ProgressView(value: _model.progress)
				.progressViewStyle(.linear)
		}
	}

	private var _status: some View {
		VStack(alignment: .leading, spacing: 10) {
			HStack(spacing: 16) {
				_check(.localized("Certificate"), _model.key != nil)
				_check(.localized("Provisioning"), _model.profile != nil)
			}
			if let message = _model.message {
				Text(message)
					.font(.footnote)
					.foregroundStyle(Color(uiColor: .secondaryLabel))
					.fixedSize(horizontal: false, vertical: true)
			}
			if (_model.key != nil && _model.profile != nil) || _model.lockedZip != nil {
				HStack {
					SecureField(.localized("Password"), text: $_model.password)
						.textFieldStyle(.roundedBorder)
					Button(.localized("Import")) { _model.importTapped() }
						.buttonStyle(.borderedProminent)
				}
			}
		}
		.padding()
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(.bar)
	}

	private func _check(_ title: String, _ done: Bool) -> some View {
		Label(title, systemImage: done ? "checkmark.circle.fill" : "circle")
			.font(.subheadline)
			.foregroundStyle(done ? AnyShapeStyle(Color.green) : AnyShapeStyle(Color(uiColor: .secondaryLabel)))
	}

	private func _openAddress() {
		guard let url = SellerFiles.address(_address) else { return }
		_open(url)
	}

	/// Back through the seller's pages, then to the list of sellers.
	private func _goBack() {
		if _model.canGoBack {
			_model.webView.goBack()
		} else {
			_model.webView.stopLoading()
			_page = nil
			_detent = .medium
		}
	}

	private func _open(_ url: URL) {
		_model.load(url)
		_page = url
		_detent = .large
	}
}

private struct SellerWebView: UIViewRepresentable {
	let webView: WKWebView

	func makeUIView(context: Context) -> WKWebView { webView }
	func updateUIView(_ uiView: WKWebView, context: Context) {}
}
