import Foundation

/// A session in the garden, with the project it was for.
struct GardenStone: Identifiable, Hashable, Sendable {
    var session: Session
    var project: Project
    var id: Session.ID { session.id }
}

/// One length of the strip of sand: a day with stones in it, or days in a row without.
struct Stretch: Identifiable, Hashable, Sendable {
    var first: Day
    var last: Day
    /// In the order they were laid down.
    var stones: [GardenStone]

    var id: Day { first }
    var minutes: Int { stones.reduce(0) { $0 + $1.session.minutes } }

    /// The whole strip, oldest first, from the first session kept to today. It always ends with today by
    /// itself, whether or not anything has been done yet.
    static func strip(_ ledger: Ledger, projects: [Project], only project: Project.ID? = nil, today: Day) -> [Stretch] {
        let owners = Dictionary(projects.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func stones(on day: Day) -> [GardenStone] {
            ledger.sessions(on: day).compactMap { session in
                guard project == nil || session.projectID == project, let owner = owners[session.projectID] else { return nil }
                return GardenStone(session: session, project: owner)
            }
        }
        let used = ledger.daysWithSessions.filter { !stones(on: $0).isEmpty }
        guard let first = used.min(), let last = used.max() else { return [] }
        var strip: [Stretch] = []
        // A clock set forward and back again can leave a session after today. It still has to be shown.
        for number in first.number...max(today.number, last.number) {
            let day = Day(number: number)
            let laid = stones(on: day)
            if laid.isEmpty, day != today, let before = strip.last, before.stones.isEmpty {
                strip[strip.count - 1].last = day
            } else {
                strip.append(Stretch(first: day, last: day, stones: laid))
            }
        }
        return strip
    }
}
