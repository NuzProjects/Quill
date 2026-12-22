import SwiftUI
import CoreData
import NimbleViews
import NimbleExtensions

/// Warnings for certificates that are revoked, expired or about to expire, with one-tap re-sign.
/// Draws nothing when every certificate is fine.
struct CertificateWarnings<Content: View>: View {
	@ViewBuilder var content: (CertificateProblem) -> Content

	@AppStorage("feather.selectedCert") private var _selectedCert = 0
	@FetchRequest(
		entity: CertificatePair.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \CertificatePair.date, ascending: false)],
		animation: .snappy
	) private var _certificates: FetchedResults<CertificatePair>
	@FetchRequest(
		entity: Signed.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \Signed.date, ascending: false)],
		animation: .snappy
	) private var _apps: FetchedResults<Signed>

	var body: some View {
		// Read so a different selected certificate redraws the warnings.
		let _ = _selectedCert
		ForEach(CertificateResigner.problems(certificates: Array(_certificates), apps: Array(_apps))) { problem in
			content(problem)
		}
	}
}

struct CertificateWarningCard: View {
	let problem: CertificateProblem

	@ObservedObject private var _resigner = CertificateResigner.shared
	@State private var _isAddingPresenting = false

	var body: some View {
		VStack(alignment: .leading, spacing: 10) {
			HStack(alignment: .top, spacing: 12) {
				Image(systemName: _icon)
					.font(.title2)
					.foregroundStyle(_color)
				VStack(alignment: .leading, spacing: 3) {
					Text(_title)
						.font(.headline)
					Text(_message)
						.font(.footnote)
						.foregroundStyle(.secondary)
						.fixedSize(horizontal: false, vertical: true)
				}
				Spacer(minLength: 0)
			}
			CertificateResignButton(problem: problem, onAdd: { _isAddingPresenting = true })
				.buttonStyle(.borderedProminent)
				.tint(_color)
		}
		.padding(14)
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(_color.opacity(0.12)))
		.sheet(isPresented: $_isAddingPresenting) {
			CertificatesAddView()
				.presentationDetents([.medium, .large])
		}
	}

	private var _color: Color { problem.health == .expiringSoon ? .orange : .red }

	private var _icon: String {
		switch problem.health {
		case .revoked: return "xmark.octagon.fill"
		case .expired: return "calendar.badge.minus"
		default: return "clock.badge.exclamationmark.fill"
		}
	}

	private var _title: String {
		let name = problem.certificate.displayName
		switch problem.health {
		case .revoked: return .localized("%@ was revoked", arguments: name)
		case .expired: return .localized("%@ has expired", arguments: name)
		default:
			let time = problem.certificate.expiration?.expirationInfo().formatted ?? ""
			return .localized("%@ is expiring", arguments: name) + (time.isEmpty ? "" : " (\(time))")
		}
	}

	private var _message: String {
		let count = problem.apps.count
		let apps: String = count == 1
			? problem.apps.first?.name ?? .localized("1 app")
			: .localized("%lld apps", arguments: count)
		guard let replacement = problem.replacement else {
			return count == 0
				? .localized("Add a new certificate to keep signing apps.")
				: .localized("Add a new certificate, then re-sign %@.", arguments: apps)
		}
		if count == 0 { return .localized("No apps in your Library need re-signing.") }
		if replacement.objectID == problem.certificate.objectID {
			return .localized("Re-sign %@ to get a new 7 days.", arguments: apps)
		}
		return .localized("Re-sign %@ with %@. If iOS refuses to install one, delete the old app from your Home Screen first, which erases its data.", arguments: apps, replacement.displayName)
	}
}

/// Re-sign the affected apps, or add a certificate when none would help.
struct CertificateResignButton: View {
	let problem: CertificateProblem
	var onAdd: () -> Void

	@ObservedObject private var _resigner = CertificateResigner.shared

	var body: some View {
		if problem.replacement == nil {
			Button(.localized("Add Certificate"), systemImage: "plus", action: onAdd)
		} else if !problem.apps.isEmpty {
			Button(
				problem.apps.count == 1 ? String.localized("Re-sign and Install") : String.localized("Re-sign All %lld Apps", arguments: problem.apps.count),
				systemImage: "signature"
			) {
				_resigner.resign(problem)
			}
			.disabled(_resigner.isRunning)
		}
	}
}
