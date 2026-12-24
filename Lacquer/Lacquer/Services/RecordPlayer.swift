import Foundation

/// The machine that makes the sound. View models talk to this and never to the audio system.
@MainActor
protocol RecordPlayer: AnyObject {
    /// Called when a track has played to its end.
    var onEnd: (() -> Void)? { get set }
    /// Called when something outside the app stops the music, or lets it go on.
    var onInterruption: ((Interruption) -> Void)? { get set }

    /// Puts a track on with the needle up. False if it could not be made ready, or something else was cued meanwhile.
    func cue(_ track: Track, at seconds: Double) async -> Bool
    /// Gets a track ready in advance, when there is nothing better to do.
    func prepare(_ track: Track)
    /// How loud a track really is along its length, 0 to 1, measured from its recording.
    func groove(of track: Track) async -> [Float]
    /// Lowers the needle. Throws if there is no sound to be had.
    func play() throws
    func pause()
    func seek(to seconds: Double)
    func setSpeed(_ rate: Double)
    /// A hand on the record turns it at this speed, where 1 is 33 turns a minute. Nil lets go.
    func hold(at rate: Double?)

    /// Where the needle is, in seconds from the start of the track.
    var seconds: Double { get }
}

enum Interruption: Sendable, Hashable {
    /// A phone call, an alarm, or another app that wants the speaker.
    case began
    case ended(mayResume: Bool)
    /// Headphones came out. Nobody wants the room to hear the rest.
    case unplugged
}

/// Keeps time and makes no sound. For previews, tests and pictures.
@MainActor
final class SilentPlayer: RecordPlayer {
    var onEnd: (() -> Void)?
    var onInterruption: ((Interruption) -> Void)?
    /// Set to make `play` fail, as it does when another app holds the speaker.
    var refusesToPlay = false
    private(set) var track: Track?
    private(set) var isRunning = false
    private var rate = 1.0
    private var hand: Double?
    private var base = 0.0
    private var since: Date?
    private let now: () -> Date
    private let room: RecordingRoom?

    /// Without a `room` nothing is recorded, and grooves come back empty.
    init(room: RecordingRoom? = .shared, now: @escaping () -> Date = { Date() }) { (self.room, self.now) = (room, now) }

    func cue(_ track: Track, at seconds: Double) async -> Bool {
        (self.track, base, isRunning, since) = (track, seconds, false, nil)
        return true
    }

    func prepare(_ track: Track) {}
    func groove(of track: Track) async -> [Float] { await room?.envelope(of: track) ?? [] }

    func play() throws {
        if refusesToPlay { throw PlayerFault.noSound }
        settle()
        (isRunning, since) = (true, now())
    }

    func pause() {
        settle()
        (isRunning, since) = (false, nil)
    }

    func seek(to seconds: Double) { (base, since) = (seconds, isRunning ? now() : nil) }

    func setSpeed(_ rate: Double) { settle(); self.rate = rate }

    func hold(at rate: Double?) { settle(); hand = rate }

    var seconds: Double {
        guard let since else { return base }
        return min(max(base + now().timeIntervalSince(since) * (hand ?? rate), 0), track?.seconds ?? .infinity)
    }

    private func settle() { (base, since) = (seconds, isRunning ? now() : nil) }
}

enum PlayerFault: Error { case noSound }
