import Foundation

/// Reads words aloud. A protocol, so that tests and previews are quiet.
@MainActor
protocol Speaker: AnyObject {
    /// Whether there is a voice for this language on the device.
    func canSpeak(_ language: String) -> Bool
    /// Returns when the word has been said, or cut short.
    func speak(_ text: String, in language: String) async
    func stop()
}

/// Says nothing, and takes about as long over it as a real voice would.
@MainActor
final class SilentSpeaker: Speaker {
    private(set) var said: [String] = []
    private let voices: Set<String>
    private let length: Duration

    init(voices: Set<String> = ["es-ES", "it-IT", "ja-JP"], length: Duration = .milliseconds(900)) {
        (self.voices, self.length) = (voices, length)
    }

    func canSpeak(_ language: String) -> Bool { voices.contains(language) }

    func speak(_ text: String, in language: String) async {
        said.append(text)
        try? await Task.sleep(for: length)
    }

    func stop() {}
}
