import SwiftUI
import WidgetKit

@main
struct QuillWidgetsBundle: WidgetBundle {
	var body: some Widget {
		CertificateWidget()
		LibraryWidget()
		if #available(iOS 18.0, *) {
			ImportIPAControl()
			UpdatesControl()
			PasteLinkControl()
			SignLatestControl()
			CertificateStatusControl()
		}
	}
}
