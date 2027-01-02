import SwiftUI

/// The check before signing, and signing itself.
extension SigningView {
	@ViewBuilder
	func _preSignCheck() -> some View {
		Section {
			if let issues = _checkIssues {
				if issues.isEmpty {
					Label(String.localized("Ready to sign"), systemImage: "checkmark.circle.fill")
						.foregroundStyle(.green)
				} else {
					ForEach(issues) { issue in
						Label {
							Text(issue.message).font(.footnote)
						} icon: {
							Image(systemName: issue.icon)
								.foregroundStyle(issue.isBlocking ? Color.red : Color.orange)
						}
					}
				}
			} else {
				HStack(spacing: 8) {
					ProgressView()
					Text(.localized("Checking…")).font(.footnote).foregroundStyle(.secondary)
				}
			}

			if let report = _entitlements {
				NavigationLink {
					EntitlementsReportView(report: report)
				} label: {
					LabeledContent {
						Text(_entitlementSummary(report))
					} label: {
						Label(String.localized("Entitlements"), systemImage: "key")
					}
				}
			}
		} header: {
			Text(.localized("Pre-sign Check"))
		}
	}

	var _checkKey: String {
		[
			"\(_temporaryCertificate)",
			_temporaryOptions.appIdentifier ?? "",
			"\(_temporaryOptions.removeProvisioning)",
			"\(_temporaryOptions.signingOption)",
			_temporaryOptions.appEntitlementsFile?.path ?? "",
			_temporaryOptions.injectionFiles.map(\.path).joined(separator: ","),
			_temporaryOptions.keptExtensions.joined(separator: ",")
		].joined(separator: "|")
	}

	private func _entitlementSummary(_ report: EntitlementsReport) -> String {
		if !report.notAllowed.isEmpty || !report.dropped.isEmpty {
			return String(format: .localized("%ld won't work"), report.notAllowed.count + report.dropped.count)
		}
		return report.kept.isEmpty ? String.localized("None") : String(format: .localized("%ld kept"), report.kept.count)
	}

	private var _effectiveIdentifier: String? {
		_temporaryOptions.appIdentifier ?? app.identifier
	}

	private func _currentIssues() -> [AppCompatibility.Issue] {
		(_temporaryOptions.signingOption == .default && _temporaryOptions.removeProvisioning ? [.provisioningRemoved] : [])
		+ AppCompatibility.issues(
			for: app,
			certificate: _temporaryOptions.signingOption == .default ? _selectedCert() : nil,
			identifier: _effectiveIdentifier,
			appMegabytes: _appMegabytes,
			keptExtensions: Set(_temporaryOptions.keptExtensions)
		)
		+ AppCompatibility.issues(for: _entitlements)
		+ AppCompatibility.issues(for: _tweakFindings, order: _temporaryOptions.injectionFiles)
	}

	@MainActor
	func _runCheck() async {
		if _extensionCount == nil, let directory = Storage.shared.getAppDirectory(for: app) {
			_extensionCount = AppCompatibility.appExtensions(in: directory).count
		}
		if _appMegabytes == nil {
			let directory = Storage.shared.getAppDirectory(for: app)
			_appMegabytes = await Task.detached(priority: .userInitiated) {
				directory.map(SigningProgress.megabytes) ?? 0
			}.value
		}

		let input = EntitlementsReport.Input.make(
			app: app,
			certificate: _temporaryOptions.signingOption == .default ? _selectedCert() : nil,
			customFile: _temporaryOptions.appEntitlementsFile
		)
		let report = await Task.detached(priority: .userInitiated) {
			EntitlementsReport.make(input)
		}.value

		let files = _temporaryOptions.injectionFiles
		var findings: [URL: [TweakInspector.Finding]] = [:]
		if !files.isEmpty {
			findings = await TweakInspector.inspect(files, context: .make(app: app, identifier: _effectiveIdentifier))
		}

		guard !Task.isCancelled else { return }
		_entitlements = report
		_tweakFindings = findings
		let issues = _currentIssues()
		withAnimation(.snappy) { _checkIssues = issues }
	}

	func _start() {
		guard
			_selectedCert() != nil || _temporaryOptions.signingOption != .default
		else {
			UIAlertController.showAlertWithOk(
				title: .localized("No Certificate"),
				message: .localized("Please go to settings and import a valid certificate"),
				isCancel: true
			)
			return
		}

		let issues = _currentIssues()
		if let blocking = issues.first(where: \.isBlocking) {
			UINotificationFeedbackGenerator().notificationOccurred(.error)
			UIAlertController.showAlertWithOk(
				title: .localized("Can't Sign Yet"),
				message: blocking.message
			)
			return
		}
		let warnings = issues.filter { !$0.isAdvisory }
		guard warnings.isEmpty else {
			UIAlertController.showAlert(
				title: .localized("This App May Not Work"),
				message: warnings.map(\.message).joined(separator: "\n\n"),
				actions: [
					UIAlertAction(title: .localized("Sign Anyway"), style: .destructive) { _ in _beginSigning() },
					UIAlertAction(title: .localized("Cancel"), style: .cancel)
				]
			)
			return
		}
		_beginSigning()
	}

	private func _beginSigning() {
		let generator = UIImpactFeedbackGenerator(style: .light)
		generator.impactOccurred()
		_isSigning = true
		_storeLook()

		let options = _temporaryOptions
		FR.signPackageFile(
			app,
			using: options,
			icon: appIcon,
			certificate: _selectedCert()
		) { result in
			switch result {
			case .success(let signed):
				if options.post_installAppAfterSigned {
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NotificationCenter.default.post(name: Notification.Name("Quill.installApp"), object: signed) }
				}
				if let replacementUUID, replacementUUID != signed.uuid, let old = Storage.shared.app(withUUID: replacementUUID) {
					Storage.shared.deleteApp(for: old)
				}
				if options.post_deleteAppAfterSigned, !app.isSigned {
					Storage.shared.deleteApp(for: app)
				}
				dismiss()
			case .failure(let error):
				if error is CancellationError { return }
				UIAlertController.showAlert(
					title: "Error",
					message: error.localizedDescription,
					actions: [UIAlertAction(title: .localized("Dismiss"), style: .cancel) { _ in dismiss() }]
				)
			}
		}
		dismiss()
	}
}
