#if !targetEnvironment(macCatalyst)

import AVFoundation

class BackgroundAudioManager {
	static let shared = BackgroundAudioManager()
	private let _engine = AVAudioEngine()
	private var _silence: AVAudioSourceNode?
	private var _isStarted = false
	private var _isHeld = false

	private init() {}

	func start() {
		_isStarted = true
		_play()
	}

	func stop() {
		_isStarted = false
		_pauseIfUnused()
	}

	/// Keeps it going through other work's `stop()`, for something that lasts until it's turned off.
	func setHeld(_ isHeld: Bool) {
		guard isHeld != _isHeld else { return }
		_isHeld = isHeld
		if isHeld { _play() } else { _pauseIfUnused() }
	}

	private func _pauseIfUnused() {
		guard !_isStarted, !_isHeld else { return }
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
			print("failed to start engine:", error)
		}
	}
}

#endif
