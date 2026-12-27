import SwiftUI
import NimbleExtensions

/// Installed apps that are about to stop opening and that no certificate warning already covers.
/// An app can run out before its certificate does, such as one signed with an Apple ID a week ago.
/// Draws nothing when every app is fine.
struct ExpiringAppsWarning<Content: View>: View {
	/// Newest first.
	let apps: [Signed]
	@ViewBuilder var content: (ExpiringAppsProblem) -> Content

	@FetchRequest(
		entity: CertificatePair.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \CertificatePair.date, ascending: false)],
		animation: .snappy
	) private var _certificates: FetchedResults<CertificatePair>
	@ObservedObject private var _refresher = AutoRefresher.shared
	/// Redraws on returning to Quill, since the days left may have changed.
	@Environment(\.scenePhase) private var _scenePhase

	var body: some View {
		let _ = _scenePhase
		ForEach(_problems) { content($0) }
	}

	@MainActor
	private var _problems: [ExpiringAppsProblem] {
		let covered = Set(
			CertificateResigner.problems(certificates: Array(_certificates), apps: apps)
				.flatMap(\.apps)
				.compactMap(\.identifier)
		)
		let expiring = _refresher.expiring(among: apps).filter { !covered.contains($0.identifier) }
		guard !expiring.isEmpty else { return [] }
		// Only apps with a copy in the Library can be signed again from here.
		let fixable = Set(expiring.map(\.identifier)).intersection(apps.compactMap(\.identifier))
		return [ExpiringAppsProblem(apps: expiring, fixable: fixable)]
	}
}

struct ExpiringAppsProblem: Identifiable {
	/// Soonest first, never empty.
	let apps: [AutoRefresher.Expiring]
	let fixable: Set<String>
	let id = "expiring-apps"
}

struct ExpiringAppsCard: View {
	let problem: ExpiringAppsProblem

	@ObservedObject private var _refresher = AutoRefresher.shared
	@ObservedObject private var _resigner = CertificateResigner.shared

	private var _expired: Bool { problem.apps.contains { $0.expiry <= Date() } }
	private var _color: Color { _expired ? .red : .orange }

	var body: some View {
		VStack(alignment: .leading, spacing: 10) {
			HStack(alignment: .top, spacing: 12) {
				Image(systemName: "clock.badge.exclamationmark.fill")
					.font(.title2)
					.foregroundStyle(_color)
				VStack(alignment: .leading, spacing: 3) {
					Text(_title(problem.apps))
						.font(.headline)
					Text(_message(problem.apps, canFix: !problem.fixable.isEmpty))
						.font(.footnote)
						.foregroundStyle(.secondary)
						.fixedSize(horizontal: false, vertical: true)
				}
				Spacer(minLength: 0)
			}
			if !problem.fixable.isEmpty {
				Button(
					problem.fixable.count == 1 ? String.localized("Re-sign and Install") : String.localized("Re-sign All %lld Apps", arguments: problem.fixable.count),
					systemImage: "signature"
				) {
					let fixable = problem.fixable
					Task { await _refresher.refresh(.asked, only: fixable) }
				}
				.buttonStyle(.borderedProminent)
				.tint(_color)
				.disabled(_refresher.isRunning || _resigner.isRunning)
			}
		}
		.padding(14)
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(_color.opacity(0.12)))
	}

	private func _title(_ expiring: [AutoRefresher.Expiring]) -> String {
		let now = Date()
		guard expiring.count == 1, let app = expiring.first else {
			return expiring.allSatisfy { $0.expiry <= now }
				? .localized("%lld apps have stopped opening", arguments: expiring.count)
				: .localized("%lld apps stop opening soon", arguments: expiring.count)
		}
		return app.expiry <= now
			? .localized("%@ has stopped opening", arguments: app.name)
			: .localized("%@ stops opening %@", arguments: app.name, _when(app.expiry))
	}

	private func _message(_ expiring: [AutoRefresher.Expiring], canFix: Bool) -> String {
		guard canFix else {
			return .localized("Install Quill again with the tool you first installed it with.")
		}
		guard expiring.count > 1, let first = expiring.first else {
			return .localized("Re-sign and install it to keep using it.")
		}
		let names = expiring.map(\.name).formatted(.list(type: .and))
		return first.expiry <= Date()
			? .localized("%@. Re-sign and install them to keep using them.", arguments: names)
			: .localized("%@. The first one stops %@.", arguments: names, _when(first.expiry))
	}

	/// "today", "tomorrow" or "in 3 days".
	private func _when(_ date: Date) -> String {
		let calendar = Calendar.current
		let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: date)).day ?? 0
		switch days {
		case ...0: return .localized("today")
		case 1: return .localized("tomorrow")
		default: return .localized("in %lld days", arguments: days)
		}
	}
}
