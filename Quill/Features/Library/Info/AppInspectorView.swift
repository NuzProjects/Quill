import SwiftUI
import NimbleViews

/// "Inspect App": everything inside an IPA, explained in plain words.
struct AppInspectorView: View {
	var app: AppInfoPresentable
	@State private var _inspection: AppInspection?
	@State private var _blockers: [String] = []

	private static let _palette: [Color] = [.accentColor, .orange, .purple, .green, .pink, .teal, .gray]

	var body: some View {
		List {
			if let inspection = _inspection {
				_verdictSection()
				_sizeSection(inspection)
				_compatibilitySection(inspection)
				_permissionsSection(inspection)
				_librariesSection(inspection)
				_partsSection(.localized("Frameworks"), parts: inspection.frameworks, systemImage: "shippingbox")
				_partsSection(.localized("Extensions"), parts: inspection.extensions + [inspection.watchApp].compactMap { $0 }, systemImage: "puzzlepiece.extension")
				_featuresSection(inspection)
			} else {
				HStack {
					Spacer()
					ProgressView()
					Spacer()
				}
				.listRowBackground(EmptyView())
			}
		}
		.navigationTitle(.localized("Inspect App"))
		.navigationBarTitleDisplayMode(.inline)
		.task {
			guard _inspection == nil, let bundle = Storage.shared.getAppDirectory(for: app) else { return }
			let result = await Task.detached(priority: .userInitiated) { AppInspector.inspect(bundle) }.value
			let blockers = AppInspector.blockers(result, isPhone: UIDevice.current.userInterfaceIdiom == .phone)
			withAnimation(.smooth) {
				_inspection = result
				_blockers = blockers
			}
		}
	}

	private func _bytes(_ value: Int64) -> String {
		ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
	}

	/// The answer most people open this for: will it run here?
	@ViewBuilder
	private func _verdictSection() -> some View {
		Section {
			if _blockers.isEmpty {
				Label(.localized("Should run on this device"), systemImage: "checkmark.circle.fill")
					.foregroundStyle(.green)
			} else {
				Label(.localized("Won't run on this device"), systemImage: "xmark.octagon.fill")
					.foregroundStyle(.red)
					.font(.headline)
				ForEach(_blockers, id: \.self) { reason in
					Text(reason)
						.font(.subheadline)
				}
			}
		} footer: {
			Text(_blockers.isEmpty
				 ? String.localized("Quill checked the iOS version, device type, architecture, encryption and libraries. Your certificate is checked when you sign.")
				 : "")
		}
	}

	@ViewBuilder
	private func _librariesSection(_ inspection: AppInspection) -> some View {
		let notable = inspection.linkedLibraries.filter { $0.kind != .bundled }
		if !notable.isEmpty {
			NBSection(.localized("Added and Missing Libraries")) {
				ForEach(notable) { library in
					LabeledContent {
						Text(_libraryLabel(library.kind))
							.foregroundStyle(library.kind == .injected ? Color.orange : Color.red)
					} label: {
						VStack(alignment: .leading, spacing: 2) {
							Text(library.name)
							Text(library.path)
								.font(.caption.monospaced())
								.foregroundStyle(.secondary)
								.lineLimit(2)
								.truncationMode(.middle)
						}
					}
				}
			} footer: {
				Text(.localized("Added libraries are usually tweaks injected into the app. Missing ones point at files that aren't inside the app, so it will crash when it opens unless you inject them or remove the link in the signing options."))
			}
		}
	}

	private func _libraryLabel(_ kind: AppInspection.LinkedLibrary.Kind) -> String {
		switch kind {
		case .bundled: return .localized("Included")
		case .injected: return .localized("Added")
		case .missing: return .localized("Missing")
		case .jailbreakOnly: return .localized("Jailbreak Only")
		}
	}

	@ViewBuilder
	private func _sizeSection(_ inspection: AppInspection) -> some View {
		NBSection(.localized("Size")) {
			VStack(alignment: .leading, spacing: 10) {
				Text(_bytes(inspection.totalBytes))
					.font(.title2.weight(.semibold))
				GeometryReader { proxy in
					HStack(spacing: 2) {
						ForEach(Array(inspection.sizeBreakdown.enumerated()), id: \.element.id) { index, slice in
							Rectangle()
								.fill(Self._palette[index % Self._palette.count])
								.frame(width: max(3, proxy.size.width * CGFloat(slice.bytes) / CGFloat(max(1, inspection.totalBytes))))
						}
					}
					.clipShape(Capsule())
				}
				.frame(height: 12)
			}
			.padding(.vertical, 4)

			ForEach(Array(inspection.sizeBreakdown.enumerated()), id: \.element.id) { index, slice in
				LabeledContent {
					Text(_bytes(slice.bytes))
				} label: {
					Label {
						Text(slice.label)
					} icon: {
						Image(systemName: slice.systemImage)
							.foregroundStyle(Self._palette[index % Self._palette.count])
					}
				}
			}
		} footer: {
			Text(inspection.watchApp != nil || inspection.languages.count > 3
				 ? String.localized("You can make the app smaller by removing the Apple Watch app and unused languages in the signing options.")
				 : "")
		}
	}

	@ViewBuilder
	private func _compatibilitySection(_ inspection: AppInspection) -> some View {
		// Two inits on purpose: an `if` that is empty inside a footer closure leaves a tall blank area.
		if inspection.isEncrypted {
			NBSection(.localized("Compatibility")) {
				_compatibilityRows(inspection)
			} footer: {
				Text(.localized("Encrypted apps won't open after signing. Use a decrypted IPA instead."))
			}
		} else {
			NBSection(.localized("Compatibility")) {
				_compatibilityRows(inspection)
			}
		}
	}

	@ViewBuilder
	private func _compatibilityRows(_ inspection: AppInspection) -> some View {
		if let minimum = inspection.minimumOS {
			LabeledContent(.localized("Requires"), value: "iOS \(minimum)")
		}
		if !inspection.devices.isEmpty {
			LabeledContent(.localized("Made For"), value: ListFormatter.localizedString(byJoining: inspection.devices))
		}
		if !inspection.architectures.isEmpty {
			LabeledContent(.localized("Architectures"), value: inspection.architectures.joined(separator: ", "))
		}
		if let sdk = inspection.builtWithSDK {
			LabeledContent(.localized("Built For"), value: sdk)
		}
		if let xcode = inspection.builtWithXcode {
			LabeledContent(.localized("Built With"), value: xcode)
		}
		LabeledContent(.localized("App Store Encryption")) {
			if inspection.isEncrypted {
				Label(.localized("Encrypted"), systemImage: "lock.fill")
					.foregroundStyle(.red)
			} else {
				Label(.localized("Decrypted"), systemImage: "lock.open")
					.foregroundStyle(.green)
			}
		}
	}

	@ViewBuilder
	private func _permissionsSection(_ inspection: AppInspection) -> some View {
		NBSection(.localized("Permissions It Can Ask For")) {
			if inspection.permissions.isEmpty {
				Text(.localized("This app doesn't ask for any permissions."))
					.foregroundStyle(.secondary)
			} else {
				ForEach(inspection.permissions) { permission in
					VStack(alignment: .leading, spacing: 2) {
						Text(permission.name)
						if !permission.reason.isEmpty {
							Text(permission.reason)
								.font(.footnote)
								.foregroundStyle(.secondary)
						}
					}
				}
			}
		}
	}

	@ViewBuilder
	private func _partsSection(_ title: String, parts: [AppInspection.Part], systemImage: String) -> some View {
		if !parts.isEmpty {
			NBSection(title) {
				ForEach(parts) { part in
					LabeledContent {
						Text(_bytes(part.bytes))
					} label: {
						VStack(alignment: .leading, spacing: 2) {
							Text(part.name)
							if let detail = part.detail {
								Text(detail)
									.font(.footnote)
									.foregroundStyle(.secondary)
							}
						}
					}
				}
			}
		}
	}

	@ViewBuilder
	private func _featuresSection(_ inspection: AppInspection) -> some View {
		NBSection(.localized("Features")) {
			LabeledContent(.localized("Entitlements"), value: "\(inspection.entitlementCount)")
			LabeledContent(.localized("Shows in Files"), value: inspection.supportsFiles ? String.localized("Yes") : String.localized("No"))
			if !inspection.backgroundModes.isEmpty {
				LabeledContent(.localized("Runs in Background For"), value: ListFormatter.localizedString(byJoining: inspection.backgroundModes))
			}
			if !inspection.urlSchemes.isEmpty {
				LabeledContent(.localized("Link Schemes"), value: inspection.urlSchemes.map { "\($0)://" }.joined(separator: ", "))
			}
			LabeledContent(.localized("Languages"), value: inspection.languages.isEmpty ? "—" : "\(inspection.languages.count)")
		} footer: {
			Text(inspection.languages.isEmpty ? "" : ListFormatter.localizedString(byJoining: inspection.languages))
		}
	}
}
