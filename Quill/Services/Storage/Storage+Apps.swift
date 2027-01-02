import CoreData
import UIKit.UIImpactFeedbackGenerator

extension Storage {
	func addImported(uuid: String, source: URL?, bundle: Bundle) {
		let app = Imported(context: context)
		app.uuid = uuid
		app.source = source
		app.date = Date()
		app.identifier = bundle.bundleIdentifier
		app.name = bundle.name
		app.icon = bundle.iconFileName
		app.version = bundle.version

		saveContext()
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
	}

	func addSigned(uuid: String, source: URL?, certificate: CertificatePair?, bundle: Bundle) {
		let app = Signed(context: context)
		app.uuid = uuid
		app.source = source
		app.date = Date()
		app.certificate = certificate
		app.identifier = bundle.bundleIdentifier
		app.name = bundle.name
		app.icon = bundle.iconFileName
		app.version = bundle.version

		saveContext()
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
	}
}
