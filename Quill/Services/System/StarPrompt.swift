import UIKit
import NimbleExtensions

/// Asks for a GitHub star at a random moment, at most once a day, for one week.
@MainActor
enum StarPrompt {
	private static let startedKey = "Quill.starPrompt.started"
	private static let lastShownKey = "Quill.starPrompt.lastShown"
	private static let starredKey = "Quill.starPrompt.starred"
	private static let repository = URL(string: "https://github.com/NuzProjects/Quill")!

	private static var pending: Task<Void, Never>?

	/// Call when Quill becomes active.
	static func schedule() {
		pending?.cancel()
		guard _isDue else { return }
		pending = Task {
			var delay = UInt64.random(in: 10...90)
			// If Quill is busy then, try again a little later.
			for _ in 0..<10 {
				try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
				guard !Task.isCancelled, _isDue else { return }
				if _present() { return }
				delay = 30
			}
		}
	}

	/// Call when Quill leaves the screen.
	static func cancel() {
		pending?.cancel()
		pending = nil
	}

	private static var _isDue: Bool {
		let defaults = UserDefaults.standard
		guard !Onboarding.shouldShow else { return false }
		let started = defaults.object(forKey: startedKey) as? Date ?? Date()
		defaults.set(started, forKey: startedKey)
		return StarPromptRules.isDue(
			on: Date(),
			started: started,
			lastShown: defaults.object(forKey: lastShownKey) as? Date,
			starred: defaults.bool(forKey: starredKey)
		)
	}

	/// False when something else is on screen or in progress.
	private static func _present() -> Bool {
		guard
			UIApplication.shared.applicationState == .active,
			SigningProgress.shared.jobs.isEmpty,
			DownloadManager.shared.downloads.isEmpty,
			let top = UIApplication.topViewController(),
			let root = top.view.window?.rootViewController,
			root.presentedViewController == nil
		else { return false }

		UserDefaults.standard.set(Date(), forKey: lastShownKey)
		UIAlertController.showAlert(
			top,
			title: .localized("Liking it?"),
			message: .localized("Give a star on GitHub."),
			actions: [
				UIAlertAction(title: .localized("Not Now"), style: .cancel),
				UIAlertAction(title: .localized("Star on GitHub"), style: .default) { _ in
					UserDefaults.standard.set(true, forKey: starredKey)
					UIApplication.shared.open(repository)
				}
			]
		)
		return true
	}
}
