import Foundation
@testable import Lacquer

/// A shelf, a player that keeps time without a sound, and a clock that only moves when told.
@MainActor
final class Stage {
    let repository: MockLibraryRepository
    let deck: SilentPlayer
    let app: AppEnvironment
    private(set) var now = Stage.evening

    /// Friday 13 March 2026, in the evening.
    nonisolated static let evening = Date(timeIntervalSince1970: 1_773_430_000)

    private final class Clock { var now = Stage.evening }
    private let clock: Clock

    init(_ library: Library = Library(), _ behaviour: MockLibraryRepository.Behaviour = .normal, canWrite: Bool = true, room: RecordingRoom? = nil) {
        let clock = Clock()
        self.clock = clock
        repository = MockLibraryRepository(library, behaviour: behaviour, canWrite: canWrite)
        deck = SilentPlayer(room: room) { clock.now }
        app = AppEnvironment(repository: repository, recordPlayer: deck) { clock.now }
    }

    var player: PlayerViewModel { app.player }

    func pass(_ seconds: Double) { clock.now += seconds }

    /// Plays an album and waits until the needle is down.
    func play(_ album: Album, from track: Int = 0) async {
        if app.shelf.state.value == nil { await app.shelf.load() }
        player.play(album, from: album.tracks[track].id)
        _ = await eventually { self.deck.isRunning }
    }

    /// What has been written down.
    func saved() async throws -> Library {
        await player.settled()
        await app.mixes.settled()
        return try await repository.library()
    }

    nonisolated static func file() -> URL { URL.temporaryDirectory.appending(path: "lacquer-tests/\(UUID().uuidString)/library.json") }
}

/// The same numbers every time.
struct Dice: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 2_685_821_657_736_338_717 | 1 }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

/// Asks again and again instead of waiting a fixed time, so it is quick when things work and patient when the Mac is busy.
@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<1500 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}
