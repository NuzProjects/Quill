#if !targetEnvironment(macCatalyst)

import AVFoundation

/// Plays silence so iOS keeps Quill running in the background.
///
/// Several things can need it at once, so each says when it starts and stops needing it,
/// and the sound ends with the last one. Call it on the main thread.
class BackgroundAudioManager {
	/// What needs Quill to keep running.
	enum Use: Hashable {
		case downloads
		case signing
		/// An install screen, told apart by its server since two can be open at once.
		case install(ObjectIdentifier)
		case refresh
		case debugger
		case pairing
		case liveContainer
		/// Simulated location and device conditions, which last until they're turned off.
		case simulation
	}

	static let shared = BackgroundAudioManager()
	private let _engine = AVAudioEngine()
	private var _silence: AVAudioSourceNode?
	private var _uses: Set<Use> = []

	private init() {}

	func start(for use: Use) {
		_uses.insert(use)
		_play()
	}

	func stop(for use: Use) {
		guard _uses.remove(use) != nil, _uses.isEmpty else { return }
		_engine.stop()
		try? AVAudioSession.sharedInstance().setActive(false)
	}

	private func _play() {
		guard !_engine.isRunning else { return }
		do {
			let session = AVAudioSession.sharedInstance()

			try session.setCategory(.playback, options: [.mixWithOthers])
			try session.setActive(true)

			if _silence == nil {
				let silence = AVAudioSourceNode { _, _, _, audioBufferList -> OSStatus in
					for buffer in UnsafeMutableAudioBufferListPointer(audioBufferList) {
						memset(buffer.mData, 0, Int(buffer.mDataByteSize))
					}
					return noErr
				}
				_engine.attach(silence)
				_engine.connect(silence, to: _engine.mainMixerNode, format: nil)
				_silence = silence
			}
			try _engine.start()
		} catch {
			DevLog.shared.error(error, while: "Keeping Quill running in the background", category: "System")
		}
	}
}

#endif
