import SwiftUI
import WebKit
import NimbleViews

struct SellerImportView: View {
	private struct Seller: Identifiable {
		let name: String
		let detail: String
		let url: URL
		var id: URL { url }
	}

	private static let sellers: [Seller] = [
		Seller(name: "KravaSign", detail: "Look up your order with your UDID or Transaction ID.", url: URL(string: "https://www.kravasign.com/check-order")!),
		Seller(name: "DxSign", detail: "Open your certificate page.", url: URL(string: "https://dxsign.cc/manage")!)
	]

	@Environment(\.dismiss) private var dismiss
	@StateObject private var _model = SellerImportModel()
	@State private var _page: URL?
	@State private var _address = ""

	var onImport: () -> Void

	var body: some View {
		NBNavigationView(.localized("From Your Seller"), displayMode: .inline) {
			Group {
				if _page == nil {
					_picker
				} else {
					SellerWebView(webView: _model.webView)
						.safeAreaInset(edge: .bottom, spacing: 0) { _status }
				}
			}
			.toolbar {
				NBToolbarButton(role: .close)

				if _page != nil {
					ToolbarItemGroup(placement: .navigationBarTrailing) {
						Button {
							_model.webView.goBack()
						} label: {
							Image(systemName: "chevron.left")
						}
						.disabled(!_model.canGoBack)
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
						VStack(alignment: .leading, spacing: 2) {
							Text(seller.name)
								.foregroundStyle(.primary)
							Text(seller.detail)
								.font(.footnote)
								.foregroundStyle(Color(uiColor: .secondaryLabel))
						}
					}
				}
			} footer: {
				Text("Find your order, then download your certificate. Quill imports it for you. These sellers are independent and not part of Quill.")
			}

			NBSection(.localized("Another Seller")) {
				TextField(.localized("Website of your order page"), text: $_address)
					.keyboardType(.URL)
					.textContentType(.URL)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.onSubmit(_openAddress)
				Button(.localized("Open"), action: _openAddress)
					.disabled(SellerFiles.address(_address) == nil)
			}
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

	private func _open(_ url: URL) {
		_model.load(url)
		_page = url
	}
}

private struct SellerWebView: UIViewRepresentable {
	let webView: WKWebView

	func makeUIView(context: Context) -> WKWebView { webView }
	func updateUIView(_ uiView: WKWebView, context: Context) {}
}
