import Foundation

enum SigningFileHandlerError: Error, LocalizedError {
	case appNotFound
	case infoPlistNotFound
	case missingCertifcate
	case disinjectFailed
	case signFailed
	case certificateExpired(Date)
	case certificateRevoked
	case certificateFilesMissing
	case tweakMissing(String)

	var errorDescription: String? {
		switch self {
		case .appNotFound: "Quill couldn't find the app inside this file. The IPA may be damaged, so try downloading it again."
		case .infoPlistNotFound: "This app is missing its Info.plist, so it can't be signed. Try a different copy of the IPA."
		case .missingCertifcate: "No certificate is selected. Add or pick one in Settings → Certificates."
		case .disinjectFailed: "Quill couldn't remove the selected tweaks or libraries from this app. Try signing without removing them."
		case .signFailed: "Signing didn't finish. This usually means the certificate's password is wrong or the provisioning profile doesn't belong to the certificate. Try importing the certificate again."
		case .certificateExpired(let date): "This certificate expired on \(date.formatted(date: .abbreviated, time: .omitted)). Add a new certificate in Settings → Certificates."
		case .certificateRevoked: "Apple revoked this certificate, so apps signed with it won't open. Add a new certificate in Settings → Certificates."
		case .tweakMissing(let name): "The tweak \(name) is no longer saved on this device. Remove it under Tweaks and try again."
		case .certificateFilesMissing: "This certificate's files are missing. Delete it and import it again in Settings → Certificates."
		}
	}

	@MainActor
	static func check(_ certificate: CertificatePair?) throws {
		guard let certificate else { throw missingCertifcate }
		if certificate.revoked { throw certificateRevoked }
		// An Apple ID gets a new profile while signing, so a lapsed 7 days doesn't stop it.
		if let expiration = certificate.expiration, expiration < Date(), !AppleIDAccount.isAppleID(certificate) { throw certificateExpired(expiration) }
		guard
			Storage.shared.getFile(.certificate, from: certificate) != nil,
			AppleIDAccount.isAppleID(certificate) || Storage.shared.getFile(.provision, from: certificate) != nil
		else { throw certificateFilesMissing }
	}
}
