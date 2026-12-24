@testable import Facet
import Foundation

/// Thursday 24 December 2026, nine in the morning in Madrid.
enum Bench {
    static let zone = TimeZone(identifier: "Europe/Madrid")!
    static let today = Day(2026, 12, 24)
    static let clock = DayClock(rolloverHour: 4, timeZone: zone)
    static let time = at(today)
    static let samples = SampleLibrary.make(today: today, clock: clock)
    static let spanish = SampleLibrary.deckID(0)

    static func at(_ day: Day, hour: Int = 9, minute: Int = 0) -> FixedTime { FixedTime(day, hour: hour, minute: minute, timeZone: zone) }

    static func repository(_ library: Library = samples, _ behaviour: MockLibraryRepository.Behaviour = .normal) -> MockLibraryRepository {
        MockLibraryRepository(library, behaviour: behaviour)
    }

    /// One deck of plain new cards, named by their words.
    static func deck(_ words: [String], mode: StudyMode = .recall) -> Deck {
        var deck = Deck(name: "Words", language: "es-ES", stone: StoneChoice(cut: .round, seed: 5))
        deck.mode = mode
        deck.cards = words.map { Card(front: $0, back: "to \($0)") }
        return deck
    }

    static func temporaryFile() -> URL {
        URL.temporaryDirectory.appending(path: "facet-tests/\(UUID().uuidString)/library.json")
    }
}

/// Polls instead of sleeping a fixed time, so it is quick when things work.
@MainActor
func eventually(_ condition: () async -> Bool) async -> Bool {
    for _ in 0..<300 {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return await condition()
}
