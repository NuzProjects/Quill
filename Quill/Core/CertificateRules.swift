import Foundation

/// The facts about a certificate that decide whether apps signed with it need re-signing.
struct CertificateSnapshot: Equatable {
	let id: String
	let expiration: Date?
	let revoked: Bool
	/// Apple ID certificates get a new profile on every signing, so they can renew themselves.
	let isAppleID: Bool
}

enum CertificateHealth: Equatable {
	case good, expiringSoon, expired, revoked
}

enum CertificateRules {
	/// Imported certificates warn two weeks ahead.
	static let soonDays = 14.0
	/// Apple ID profiles only last 7 days, so warning two weeks ahead would never stop.
	static let appleIDSoonDays = 2.0

	static func health(of certificate: CertificateSnapshot, now: Date = Date()) -> CertificateHealth {
		if certificate.revoked { return .revoked }
		guard let expiration = certificate.expiration else { return .good }
		if expiration <= now { return .expired }
		let days = certificate.isAppleID ? appleIDSoonDays : soonDays
		return expiration.timeIntervalSince(now) < days * 86400 ? .expiringSoon : .good
	}

	/// The certificate to re-sign with when `old` needs replacing, or nil when there's none that would help.
	static func replacement(for old: CertificateSnapshot, candidates: [CertificateSnapshot], selectedID: String?, now: Date = Date()) -> CertificateSnapshot? {
		// The same Apple ID renews the profile, and keeps each app's identifier.
		if old.isAppleID, !old.revoked { return old }
		let working = candidates.filter { candidate in
			guard candidate.id != old.id, !candidate.revoked else { return false }
			// Another Apple ID changes app identifiers, so only use one the person picked.
			if candidate.isAppleID { return candidate.id == selectedID }
			return health(of: candidate, now: now) == .good
		}
		return working.first { $0.id == selectedID }
			?? working.max { ($0.expiration ?? .distantFuture) < ($1.expiration ?? .distantFuture) }
	}
}
