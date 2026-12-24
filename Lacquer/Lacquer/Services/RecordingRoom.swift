import Bandroom
import Foundation

/// A finished recording at a fixed address, so the audio thread can read it without touching anything Swift counts.
final class Reel: @unchecked Sendable {
    let samples: UnsafePointer<Int16>
    let frames: Int
    /// How loud the track is along its length, for drawing the groove.
    let envelope: [Float]

    init?(_ recording: Recording) {
        guard recording.frames > 4 else { return nil }
        let copy = UnsafeMutablePointer<Int16>.allocate(capacity: recording.samples.count)
        recording.samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { copy.initialize(from: base, count: source.count) }
        }
        (samples, frames, envelope) = (UnsafePointer(copy), recording.frames, recording.envelope(points: 240))
    }

    deinit { samples.deallocate() }
}

/// Plays scores into recordings, away from the main thread, and keeps the last few.
///
/// A piece takes about a second to play in, so they are made when they are about to be needed and
/// never written to disk. One is about 20 MB, which is why only a few are kept.
actor RecordingRoom {
    static let shared = RecordingRoom()

    private var shelf: [(id: Track.ID, reel: Reel)] = []
    private var sessions: [Track.ID: Task<Reel?, Never>] = [:]
    /// These are small, so every one is kept.
    private var envelopes: [Track.ID: [Float]] = [:]
    private let capacity = 3
    var count: Int { shelf.count }

    /// Somebody waiting to hear it is worth hurrying for. Getting ahead is not.
    func reel(for track: Track, priority: TaskPriority = .userInitiated) async -> Reel? {
        if let place = shelf.firstIndex(where: { $0.id == track.id }) {
            shelf.append(shelf.remove(at: place))
            return shelf.last?.reel
        }
        // Waiting for a session that is already under way lifts it to the priority of whoever is waiting.
        let session = sessions[track.id] ?? Task.detached(priority: priority) {
            Mixdown.record(Composer.compose(track.piece)).flatMap(Reel.init)
        }
        sessions[track.id] = session
        let reel = await session.value
        sessions[track.id] = nil
        if let reel, !shelf.contains(where: { $0.id == track.id }) {
            shelf.append((track.id, reel))
            envelopes[track.id] = reel.envelope
            if shelf.count > capacity { shelf.removeFirst() }
        }
        return reel
    }

    func envelope(of track: Track) async -> [Float] {
        if let known = envelopes[track.id] { return known }
        return await reel(for: track, priority: .utility)?.envelope ?? []
    }
}
