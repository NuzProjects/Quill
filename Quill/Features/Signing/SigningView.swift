import SwiftUI
import PhotosUI
import NimbleViews

struct SigningView: View {
	@Environment(\.dismiss) var dismiss
	@StateObject var _optionsManager = OptionsManager.shared

	@State var _temporaryOptions: Options = OptionsManager.shared.options
	@State var _temporaryCertificate: Int
	@State var _isAltPickerPresenting = false
	@State var _isFilePickerPresenting = false
	@State var _isImagePickerPresenting = false
	@State var _isSigning = false
	@State var _checkIssues: [AppCompatibility.Issue]?
	@State var _appMegabytes: Double?
	@State var _entitlements: EntitlementsReport?
	@State var _tweakFindings: [URL: [TweakInspector.Finding]] = [:]
	@State var _editingField: EditableField?
	@State var _extensionCount: Int?
	@State var _modifyExpanded = false
	@State private var _tweaksLoaded = false
	@State private var _presetLoaded = false

	enum EditableField: String, Identifiable {
		case name, identifier, version
		var id: String { rawValue }
		var title: String {
			switch self {
			case .name: .localized("Name")
			case .identifier: .localized("Identifier")
			case .version: .localized("Version")
			}
		}
	}

	@State private var _selectedPhoto: PhotosPickerItem? = nil
	@State var _isIconLinkPresenting = false
	@State var _iconLink = ""
	@State var _isDownloadingIcon = false
	@State var _rememberLook = false
	@State var appIcon: UIImage?

	@FetchRequest(
		entity: CertificatePair.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \CertificatePair.date, ascending: false)],
		animation: .snappy
	) var certificates: FetchedResults<CertificatePair>

	func _selectedCert() -> CertificatePair? {
		guard certificates.indices.contains(_temporaryCertificate) else { return nil }
		return certificates[_temporaryCertificate]
	}

	var app: AppInfoPresentable
	var replacementUUID: String?
	var preferredIdentifier: String?
	/// Tweaks chosen before this screen opened.
	var tweaks: [URL]

	init(app: AppInfoPresentable, replacementUUID: String? = nil, preferredIdentifier: String? = nil, tweaks: [URL] = []) {
		self.tweaks = tweaks
		self.replacementUUID = replacementUUID
		self.preferredIdentifier = preferredIdentifier
		self.app = app
		let storedCert = UserDefaults.standard.integer(forKey: "feather.selectedCert")
		__temporaryCertificate = State(initialValue: storedCert)
	}

	var body: some View {
		NBNavigationView("", displayMode: .inline) {
			Form {
				_customizationOptions(for: app)
				_cert()
				_preSignCheck()
				_customizationProperties(for: app)

				Rectangle()
					.foregroundStyle(.clear)
					.frame(height: 30)
					.listRowBackground(EmptyView())
			}
			.disabled(_isSigning)
			.sheet(item: $_editingField) { field in
				_editor(for: field)
			}
			.overlay {
				VStack(spacing: 0) {
					Spacer()
					NBVariableBlurView()
						.frame(height: UIDevice.current.userInterfaceIdiom == .pad ? 60 : 80)
						.rotationEffect(.degrees(180))
						.overlay {
							Button {
								_start()
							} label: {
								NBSheetButton(title: .localized("Start Signing"), style: .prominent)
									.padding()
							}
							.buttonStyle(.plain)
							.disabled(_isSigning)
							.offset(y: UIDevice.current.userInterfaceIdiom == .pad ? -20 : -40)
						}
				}
				.ignoresSafeArea(edges: .bottom)
			}

			.toolbar {
				NBToolbarButton(role: .dismiss)
				ToolbarItem(placement: .principal) {
					Image("Glyph")
						.resizable()
						.scaledToFit()
						.frame(height: 38)
				}
				NBToolbarButton(
					.localized("Reset"),
					style: .text,
					placement: .topBarTrailing
				) {
					_temporaryOptions = OptionsManager.shared.options
					appIcon = nil
					_applyReplacement()
					_tweaksLoaded = false
					_loadTweaks()
				}
			}
			.sheet(isPresented: $_isAltPickerPresenting) { SigningAlternativeIconView(app: app, appIcon: $appIcon, isModifing: .constant(true)) }
			.sheet(isPresented: $_isFilePickerPresenting) {
				FileImporterRepresentableView(
					allowedContentTypes:  [.image],
					onDocumentsPicked: { urls in
						guard let selectedFileURL = urls.first else { return }
						self.appIcon = UIImage.fromFile(selectedFileURL)?.resizeToSquare()
					}
				)
				.ignoresSafeArea()
			}
			.photosPicker(isPresented: $_isImagePickerPresenting, selection: $_selectedPhoto)
			.onChange(of: _selectedPhoto) { newValue in
				guard let newValue else { return }

				Task {
					if let data = try? await newValue.loadTransferable(type: Data.self),
					   let image = UIImage(data: data)?.resizeToSquare() {
						appIcon = image
					}
				}
			}

			.animation(.smooth, value: _isSigning)
		}
		.task(id: _checkKey) { await _runCheck() }
		.onAppear {
			if !_presetLoaded {
				_presetLoaded = true
				if let savedPreset = SigningPresets.shared.preset(for: app.identifier) {
					_temporaryOptions = savedPreset
				}
			}
			if
				_optionsManager.options.ppqProtection,
				let identifier = app.identifier,
				let cert = _selectedCert(),
				cert.ppQCheck
			{
				_temporaryOptions.appIdentifier = "\(identifier).\(_optionsManager.options.ppqString)"
			}

			if
				let currentBundleId = app.identifier,
				let newBundleId = _temporaryOptions.identifiers[currentBundleId]
			{
				_temporaryOptions.appIdentifier = newBundleId
			}

			if
				let currentName = app.name,
				let newName = _temporaryOptions.displayNames[currentName]
			{
				_temporaryOptions.appName = newName
			}

			if CustomAppLook.hasSaved(for: app.identifier) {
				_rememberLook = true
				if appIcon == nil { appIcon = CustomAppLook.icon(for: app.identifier) }
				if _temporaryOptions.appName == nil, let saved = CustomAppLook.name(for: app.identifier) {
					_temporaryOptions.appName = saved
				}
			}
			_applyReplacement()
			_loadTweaks()
		}
	}
}

extension SigningView {
	@ViewBuilder
	private func _cert() -> some View {
		NBSection(.localized("Signing")) {
			if let cert = _selectedCert() {
				NavigationLink {
					CertificatesView(selectedCert: $_temporaryCertificate)
				} label: {
					CertificatesCellView(
						cert: cert
					)
				}
			} else {
				Text(.localized("No Certificate"))
					.font(.footnote)
					.foregroundColor(.disabled())
			}
		}
	}
}

extension SigningView {
	/// Chooses the tweaks this app had last time, plus any picked in the tweak store.
	private func _loadTweaks() {
		guard !_tweaksLoaded else { return }
		_tweaksLoaded = true
		var files = TweakFiles.resolve(_temporaryOptions.injectionFiles).found
		// A signed copy already has its tweaks inside.
		let remembered = app.isSigned ? [] : TweakFiles.remembered(for: preferredIdentifier ?? app.identifier)?.found ?? []
		for file in remembered + tweaks where !files.contains(where: { $0.path == file.path }) {
			files.append(file)
		}
		_temporaryOptions.injectionFiles = files
	}

	private func _applyReplacement() {
		guard let preferredIdentifier else { return }
		_temporaryOptions.appIdentifier = preferredIdentifier
		_temporaryOptions.appVersion = nil
		if let replacementUUID, let old = Storage.shared.app(withUUID: replacementUUID), let cert = Storage.shared.getCertificate(from: old), let index = certificates.firstIndex(where: { $0.objectID == cert.objectID }) { _temporaryCertificate = index }
	}
}
