import AVFoundation

/// One low note, like a bowl struck once, when a session or a break is over.
@MainActor
final class Chime {
    nonisolated static let file = "bowl.wav"

    private var player: AVAudioPlayer?

    func play() {
        guard let url = Bundle.main.url(forResource: Self.file, withExtension: nil) else { return }
        // Ambient, so it keeps quiet when the phone does and lets music carry on.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}
