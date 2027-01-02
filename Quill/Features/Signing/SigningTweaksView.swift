import SwiftUI
import NimbleViews

struct SigningTweaksView: View {
	@State private var _isAddingPresenting = false
	@State private var _saved: [SavedTweak] = []

	@Binding var options: Options
	/// The app being signed, so tweaks can be checked against it.
	var app: AppInfoPresentable?
	@Binding var findings: [URL: [TweakInspector.Finding]]

	init(
		options: Binding<Options>,
		app: AppInfoPresentable? = nil,
		findings: Binding<[URL: [TweakInspector.Finding]]> = .constant([:])
	) {
		self._options = options
		self.app = app
		self._findings = findings
	}

	var body: some View {
		NBList(.localized("Tweaks")) {
			NBSection(.localized("Injection")) {
				SigningOptionsView.picker(
					.localized("Injection Path"),
					systemImage: "doc.badge.gearshape",
					selection: $options.injectPath,
					values: Options.InjectPath.allCases
				)
				SigningOptionsView.picker(
					.localized("Injection Folder"),
					systemImage: "folder.badge.gearshape",
					selection: $options.injectFolder,
					values: Options.InjectFolder.allCases
				)

				Toggle(isOn: $options.injectIntoExtensions) {
					Label(.localized("Inject into Extensions"), systemImage: "syringe")
				}
			}

			NBSection(.localized("Tweaks")) {
				ForEach(_saved) { tweak in
					_file(tweak: tweak.url, name: tweak.name)
				}
				ForEach(options.injectionFiles.filter { file in !_saved.contains { $0.url.path == file.path } }, id: \.absoluteString) { file in
					_file(tweak: file, name: file.lastPathComponent)
				}
				if _saved.isEmpty && options.injectionFiles.isEmpty {
					Text(verbatim: .localized("No files chosen."))
						.font(.footnote)
						.foregroundColor(.disabled())
				}
			} footer: {
				if !_saved.isEmpty || !options.injectionFiles.isEmpty {
					Text(.localized("Tap a tweak to add or remove it. Each one is checked for the right architecture, iOS version and libraries before it's injected."))
				}
			}

			Section {
				NavigationLink {
					TweakStoreView()
				} label: {
					Label(.localized("Get More Tweaks"), systemImage: "bag")
				}
			}
		}
		.onAppear { _saved = TweakFiles.all() }
		.task(id: options.injectionFiles) {
			let files = options.injectionFiles
			guard !files.isEmpty else { return }
			let context = TweakInspector.Context.make(app: app, identifier: options.appIdentifier)
			let result = await TweakInspector.inspect(files, context: context)
			guard !Task.isCancelled else { return }
			withAnimation(.snappy) {
				for (url, list) in result { findings[url] = list }
			}
		}
		.toolbar {
			NBToolbarButton(
				systemImage: "plus",
				style: .icon,
				placement: .topBarTrailing
			) {
				_isAddingPresenting = true
			}
		}
		.sheet(isPresented: $_isAddingPresenting) {
			FileImporterRepresentableView(
				allowedContentTypes: [.dylib, .deb],
				allowsMultipleSelection: true,
				onDocumentsPicked: { urls in
					guard !urls.isEmpty else { return }

					for url in urls {
						// Picked files are saved, so they're still there when the app is updated.
						do {
							let file = try TweakFiles.save(url).url
							if !options.injectionFiles.contains(where: { $0.path == file.path }) {
								options.injectionFiles.append(file)
							}
						} catch {
							UIAlertController.showAlertWithOk(title: .localized("Couldn't Save That Tweak"), message: error.localizedDescription)
						}
					}
					_saved = TweakFiles.all()
				}
			)
			.ignoresSafeArea()
		}
		.animation(.smooth, value: options.injectionFiles)
	}
}

extension SigningTweaksView {
	@ViewBuilder
	private func _file(tweak: URL, name: String) -> some View {
		let isOn = options.injectionFiles.contains { $0.path == tweak.path }
		Button {
			if isOn { options.injectionFiles.removeAll { $0.path == tweak.path } }
			else { options.injectionFiles.append(tweak) }
		} label: {
			HStack(alignment: .top, spacing: 12) {
				Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
					.foregroundStyle(isOn ? Color.accentColor : Color.secondary)
				VStack(alignment: .leading, spacing: 6) {
					Text(name)
						.foregroundStyle(.primary)
						.lineLimit(2)
					if isOn { _status(for: tweak) }
				}
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			.accessibilityAddTraits(isOn ? .isSelected : [])
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.accessibilityAddTraits(isOn ? .isSelected : [])
	}

	@ViewBuilder
	private func _status(for tweak: URL) -> some View {
		if let list = findings[tweak] {
			if list.isEmpty {
				Label(String.localized("Ready"), systemImage: "checkmark.circle.fill")
					.font(.footnote)
					.foregroundStyle(.green)
			} else {
				ForEach(list) { finding in
					Label {
						Text(_text(for: finding, in: tweak)).font(.footnote)
					} icon: {
						Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
					}
				}
			}
		} else if app != nil {
			HStack(spacing: 6) {
				ProgressView().controlSize(.small)
				Text(.localized("Checking…")).font(.footnote).foregroundStyle(.secondary)
			}
		}
	}

	/// For a .deb, name the library inside it; for a .dylib the row already names it.
	private func _text(for finding: TweakInspector.Finding, in tweak: URL) -> String {
		finding.file == tweak.lastPathComponent ? finding.message : "\(finding.file): \(finding.message)"
	}
}
