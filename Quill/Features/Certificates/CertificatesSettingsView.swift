import SwiftUI
import NimbleViews

/// Settings → Certificates: your certificates, iCloud sync and the expiry alerts in one place.
struct CertificatesSettingsView: View {
	var body: some View {
		NBList(.localized("Certificates")) {
			Section {
				NavigationLink(destination: CertificatesView()) {
					Label(.localized("All Certificates"), systemImage: "checkmark.seal")
				}
				NavigationLink(destination: CertificateSyncView()) {
					Label(.localized("iCloud Sync"), systemImage: "icloud")
				}
			} footer: {
				Text(.localized("Add and manage certificates used for signing applications."))
			}

			Section {
				Label(.localized("Expiry Alerts"), systemImage: "bell.badge")
			} footer: {
				Text(.localized("Quill notifies you 3 days and 1 day before the certificate in use expires, and checks for revocation in the background."))
			}
		}
	}
}
