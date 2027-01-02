import UIKit

enum AppleIDCodePrompt {
	@MainActor
	static func ask(appleID: String, bySMS: Bool) async -> String? {
		// Nobody can type a code while Quill refreshes apps in the background.
		guard UIApplication.shared.applicationState != .background else { return nil }
		return await withCheckedContinuation { continuation in
			let alert = UIAlertController(
				title: .localized("Verification Code"),
				message: bySMS
					? String(format: .localized("Enter the code Apple texted to the phone number for %@."), appleID)
					: String(format: .localized("Enter the code shown on your other Apple devices for %@."), appleID),
				preferredStyle: .alert
			)
			alert.addTextField {
				$0.keyboardType = .numberPad
				$0.textContentType = .oneTimeCode
				$0.placeholder = "123456"
			}
			alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel) { _ in
				continuation.resume(returning: nil)
			})
			alert.addAction(UIAlertAction(title: .localized("Continue"), style: .default) { _ in
				let text = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
				continuation.resume(returning: text.isEmpty ? nil : text)
			})
			guard let presenter = UIApplication.topViewController() else {
				continuation.resume(returning: nil)
				return
			}
			presenter.present(alert, animated: true)
		}
	}
}
