import SwiftUI
import UIKit
import NukeUI
import UserNotifications

@MainActor
final class SigningProgress: ObservableObject {
	static let shared = SigningProgress()
	enum Stage: Int {
		case copying, preparing, signing, saving, complete, failed, cancelled
		var title: String {
			switch self {
			case .copying: return .localized("Copying app")
			case .preparing: return .localized("Preparing app")
			case .signing: return .localized("Signing app")
			case .saving: return .localized("Saving signed app")
			case .complete: return .localized("Signing complete")
			case .failed: return .localized("Signing failed")
			case .cancelled: return .localized("Signing cancelled")
			}
		}
		var fraction: Double { self == .failed || self == .cancelled ? 0 : Double(rawValue) / 4 }
		var isActive: Bool { rawValue < Stage.complete.rawValue }
	}
	struct Job: Identifiable {
		let id: UUID
		let name: String
		let icon: UIImage?
		var stage: Stage
		let isUpdate: Bool
		var megabytes: Double = 0
		var failureReason: String?
		var failureDetail: String?
		let started = Date()

		func secondsLeft(at date: Date = Date()) -> Int? {
			guard stage.isActive, megabytes > 0, let rate = SigningProgress.secondsPerMegabyte else { return nil }
			let left = Int((megabytes * rate - date.timeIntervalSince(started)).rounded())
			return left >= 3 ? left : nil
		}
	}

	nonisolated private static let rateKey = "Signing.secondsPerMegabyte"
	nonisolated static var secondsPerMegabyte: Double? {
		let value = UserDefaults.standard.double(forKey: rateKey)
		return value > 0 ? value : nil
	}

	nonisolated static func megabytes(of folder: URL) -> Double {
		guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
		var bytes = 0
		for case let url as URL in enumerator {
			bytes += (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
		}
		return Double(bytes) / 1_048_576
	}
	@Published private(set) var jobs: [Job] = []
	var visibleJobs: [Job] { jobs.filter { !$0.isUpdate } }
	private var leases: [UUID: UIBackgroundTaskIdentifier] = [:]
	private var cancelled: Set<UUID> = []
	func begin(name: String, icon: UIImage? = nil, megabytes: Double = 0) -> UUID {
		let id = UUID()
		jobs.append(Job(id: id, name: name, icon: icon, stage: .copying, isUpdate: QuillUpdater.shared.phase == .signing, megabytes: megabytes))
		leases[id] = UIApplication.shared.beginBackgroundTask(withName: "Sign app") { [weak self] in
			Task { @MainActor in self?.endLease(id) }
		}
		keepAwakeInBackground()
		return id
	}

	private func keepAwakeInBackground() {
		#if !targetEnvironment(macCatalyst)
		guard jobs.filter({ $0.stage.isActive }).count == 1 else { return }
		BackgroundAudioManager.shared.start()
		#endif
	}

	private func letGoOfBackground() {
		#if !targetEnvironment(macCatalyst)
		guard !jobs.contains(where: { $0.stage.isActive }), DownloadManager.shared.downloads.isEmpty else { return }
		BackgroundAudioManager.shared.stop()
		#endif
	}

	private func notifyIfInBackground(name: String, success: Bool, reason: String? = nil) {
		guard UIApplication.shared.applicationState != .active else { return }
		let center = UNUserNotificationCenter.current()
		center.getNotificationSettings { settings in
			guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
			let content = UNMutableNotificationContent()
			content.title = success ? String.localized("Signing complete") : String.localized("Signing failed")
			content.body = reason.map { "\(name): \($0)" } ?? name
			content.sound = .default
			center.add(UNNotificationRequest(identifier: "Quill.signing.\(UUID().uuidString)", content: content, trigger: nil))
		}
	}
	func stage(_ id: UUID?, _ stage: Stage) {
		guard let id, let index = jobs.firstIndex(where: { $0.id == id }), jobs[index].stage.isActive else { return }
		jobs[index].stage = stage
	}
	func cancel(_ id: UUID) {
		guard let job = jobs.first(where: { $0.id == id }), job.stage.isActive else { return }
		cancelled.insert(id)
		stage(id, .cancelled)
		UINotificationFeedbackGenerator().notificationOccurred(.warning)
		endLease(id)
		letGoOfBackground()
		remove(id, after: 1_200_000_000)
	}
	func isCancelled(_ id: UUID) -> Bool { cancelled.contains(id) }
	func finish(_ id: UUID, success: Bool, reason: String? = nil) {
		guard !cancelled.contains(id) else { return }
		if !success, let index = jobs.firstIndex(where: { $0.id == id }) {
			jobs[index].failureReason = reason.map(Self.shortReason)
			jobs[index].failureDetail = reason
		}
		if success, let job = jobs.first(where: { $0.id == id }), job.megabytes >= 1 {
			let rate = Date().timeIntervalSince(job.started) / job.megabytes
			let blended = Self.secondsPerMegabyte.map { $0 * 0.6 + rate * 0.4 } ?? rate
			UserDefaults.standard.set(blended, forKey: Self.rateKey)
		}
		let name = jobs.first(where: { $0.id == id })?.name ?? ""
		stage(id, success ? .complete : .failed)
		UINotificationFeedbackGenerator().notificationOccurred(success ? .success : .error)
		endLease(id)
		letGoOfBackground()
		if !(jobs.first(where: { $0.id == id })?.isUpdate ?? false) { notifyIfInBackground(name: name, success: success, reason: success ? nil : reason.map(Self.shortReason)) }
		remove(id, after: success ? 1_500_000_000 : 8_000_000_000)
	}
	/// Keeps the first sentence of an error so it fits on the card.
	nonisolated static func shortReason(_ message: String) -> String {
		let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
		let firstLine = trimmed.components(separatedBy: .newlines).first ?? trimmed
		return firstLine.count > 120 ? String(firstLine.prefix(117)) + "…" : firstLine
	}
	private func remove(_ id: UUID, after delay: UInt64) {
		Task {
			try? await Task.sleep(nanoseconds: delay)
			jobs.removeAll { $0.id == id }
			cancelled.remove(id)
		}
	}
	private func endLease(_ id: UUID) {
		guard let lease = leases.removeValue(forKey: id), lease != .invalid else { return }
		UIApplication.shared.endBackgroundTask(lease)
	}
}

struct ProgressPanelIcon: View {
	let image: UIImage?
	var url: URL? = nil
	/// When set, the icon fills in as a pie like the install screen and gently pulses until it completes.
	var progress: Double? = nil
	var size: CGFloat = 42
	@State private var _isPulsing = false
	var body: some View {
		if let progress {
			let clamped = min(1, max(0, progress))
			ZStack {
				icon.opacity(0.2)
				icon.mask(
					ZStack {
						Circle().strokeBorder(Color.white, lineWidth: size > 48 ? 4.5 : 3.5)
						InstallProgressView.PieShape(progress: clamped)
							.scaleEffect(clamped >= 1 ? 2.2 : 1)
							.animation(.smooth, value: clamped >= 1)
					}
				)
				.animation(.smooth, value: clamped)
			}
			.scaleEffect(size > 48 ? (_isPulsing ? 0.85 : 0.81) : (_isPulsing ? 0.97 : 0.9))
			.animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: _isPulsing)
			.onAppear { _isPulsing = true }
		} else {
			icon
		}
	}
	private var icon: some View {
		Group {
			if let image { Image(uiImage: image).resizable().scaledToFill() }
			else if let url {
				LazyImage(url: url) { state in
					if let loaded = state.image { loaded.resizable().scaledToFill() } else { placeholder }
				}
			} else { placeholder }
		}
		.scaleEffect(1.06)
		.frame(width: size, height: size)
		.clipShape(RoundedRectangle(cornerRadius: size * .appIconCornerRatio, style: .continuous))
	}
	private var placeholder: some View {
		Image("App_Unknown").resizable().scaledToFill()
	}
}

struct ProgressPanelSurface<Content: View>: View {
	@ViewBuilder let content: () -> Content
	var body: some View {
		let shape = Capsule()
		if #available(iOS 26, *) {
			content().glassEffect(.regular, in: shape)
		} else {
			content()
				.background(.ultraThinMaterial, in: shape)
				.overlay(shape.stroke(.white.opacity(0.12)))
		}
	}
}
