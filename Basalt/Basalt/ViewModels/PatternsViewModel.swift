import Foundation
import Observation

struct PatternsContent: Hashable, Sendable {
    var hours: HourPattern
    var bestWeekday: Int
    /// Minutes on an average one of those.
    var bestWeekdayMinutes: Int
    var sessions: Int
    var fullSessions: Int
    var streak: Int
}

/// Which hours of the day focus comes in, over the last four weeks.
@MainActor
@Observable
final class PatternsViewModel {
    static let days = 28

    private(set) var state = LoadState<PatternsContent>.loading
    /// The hour under the finger, or `nil` when there is none.
    var hour: Int?

    private let repository: any GardenRepository
    private let time: any TimeSource

    init(repository: any GardenRepository, time: any TimeSource) {
        self.repository = repository
        self.time = time
    }

    func observe() async {
        let changes = await repository.changes()
        await load()
        for await _ in changes { await load() }
    }

    func load() async {
        do {
            let garden = try await repository.garden()
            let ledger = Ledger(sessions: garden.sessions, timeZone: time.timeZone), today = ledger.day(of: time.now)
            let first = today - (Self.days - 1), hours = ledger.hours(from: first, through: today)
            guard !hours.isEmpty, let best = ledger.bestWeekday(from: first, through: today) else {
                state = .empty
                return
            }
            let recent = (first.number...today.number).flatMap { ledger.sessions(on: Day(number: $0)) }
            state = .loaded(PatternsContent(hours: hours, bestWeekday: best.weekday, bestWeekdayMinutes: best.minutes, sessions: recent.count,
                                            fullSessions: recent.count(where: \.isFull), streak: ledger.streak(today: today)))
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// Moves to the next hour shown, for VoiceOver.
    func step(_ by: Int) {
        guard let hours = state.value?.hours, let peak = hours.peak else { return }
        hour = min(max((hour ?? peak) + by, hours.shown.lowerBound), hours.shown.upperBound)
    }
}
