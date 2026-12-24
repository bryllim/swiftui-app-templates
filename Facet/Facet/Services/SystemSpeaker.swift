import AVFoundation

/// The voices that come with the phone. Everything is spoken on the device.
@MainActor
final class SystemSpeaker: NSObject, Speaker {
    private let synthesizer = AVSpeechSynthesizer()
    private var waiting: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func canSpeak(_ language: String) -> Bool { AVSpeechSynthesisVoice(language: language) != nil }

    func speak(_ text: String, in language: String) async {
        stop()
        // Someone who has chosen to listen wants to hear it with the silent switch on too.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        let words = AVSpeechUtterance(string: text)
        words.voice = AVSpeechSynthesisVoice(language: language)
        // A little under conversational speed: these are words being learned.
        words.rate = AVSpeechUtteranceDefaultSpeechRate * 0.88
        await withCheckedContinuation { continuation in
            waiting = continuation
            synthesizer.speak(words)
        }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    private func finish() {
        waiting?.resume()
        waiting = nil
        if !synthesizer.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}

extension SystemSpeaker: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in finish() }
    }
}
