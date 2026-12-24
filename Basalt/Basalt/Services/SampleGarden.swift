import Foundation

/// Six weeks of believable work, counted back from now, so the first launch is not an empty one.
enum SampleGarden {
    static let projects: [Project] = [
        Project(id: id(1), name: "Thesis draft", dailyAim: 90, stone: .egg),
        Project(id: id(2), name: "Client site", dailyAim: 60, stone: .river),
        Project(id: id(3), name: "Spanish", dailyAim: 25, stone: .round),
        Project(id: id(4), name: "Reading", dailyAim: 30, stone: .loaf),
        Project(id: id(5), name: "Admin", stone: .wedge)
    ]

    /// Finished with, so put away. Its stones are still in the garden.
    static let archived = Project(id: id(6), name: "Tax return", stone: .long, isArchived: true)

    static func make(now: Date, timeZone: TimeZone = .current) -> Garden {
        var garden = Garden(projects: projects + [archived], chosen: projects[0].id)
        let today = Ledger(sessions: [], timeZone: timeZone).day(of: now)
        for back in stride(from: 41, through: 1, by: -1) {
            garden.sessions += day(today - back, seed: back, timeZone: timeZone)
        }
        for index in garden.sessions.indices.prefix(12) where index % 3 == 1 { garden.sessions[index].projectID = archived.id }
        // Today is placed before now, and kept out of yesterday if it is still early.
        let midnight = Date(today, hour: 0, timeZone: timeZone)
        for (index, plan) in [(260, 25, 0), (225, 50, 0), (95, 25, 1)].enumerated() {
            let start = now.addingTimeInterval(-Double(plan.0) * 60)
            guard start > midnight else { continue }
            garden.sessions.append(session(id(900 + index), plan.2, start, planned: plan.1, given: plan.1))
        }
        // The latest of each of these says what it was spent on.
        for (project, note) in [(0, "Chapter 3, the part about rivers"), (1, "Contact page, first pass"), (2, "Verbs, again"), (4, "Sent the invoice")] {
            guard let index = garden.sessions.lastIndex(where: { $0.projectID == projects[project].id }) else { continue }
            garden.sessions[index].note = note
        }
        return garden
    }

    private static func day(_ day: Day, seed: Int, timeZone: TimeZone) -> [Session] {
        let isWeekend = day.weekday >= 5
        // One day in nine is taken off, and weekends are light.
        guard seed % 9 != 5 else { return [] }
        let count = isWeekend ? 1 + seed % 2 : 3 + (seed * 7) % 4
        var minute = isWeekend ? (seed % 2 == 0 ? 10 : 16) * 60 + seed % 50 : 8 * 60 + 35 + (seed * 13) % 40
        return (0..<count).map { index in
            let roll = (seed * 31 + index * 17) % 23
            let planned = roll % 5 == 0 ? 50 : (roll % 7 == 3 ? 15 : 25)
            // Now and then someone knocks.
            let given = roll == 11 ? planned / 2 + 3 : planned
            let project = isWeekend ? 2 + (seed + index) % 2 : [0, 0, 1, 2, 1, 4, 3][(seed + index * 3) % 7]
            let start = Date(day, hour: minute / 60, minute: minute % 60, timeZone: timeZone)
            // Lunch takes the middle out of the day.
            minute += planned + 14 + roll * 2 + (index == 1 ? 80 : 0)
            return session(id(1_000 + seed * 10 + index), project, start, planned: planned, given: given)
        }
    }

    private static func session(_ id: UUID, _ project: Int, _ start: Date, planned: Int, given: Int) -> Session {
        Session(id: id, projectID: projects[project].id, startedAt: start, endedAt: start.addingTimeInterval(Double(given) * 60),
                focused: Double(given) * 60, planned: Double(planned) * 60)
    }

    /// The same identity every time, so previews and tests can name a session.
    private static func id(_ number: Int) -> UUID {
        UUID(uuid: (0xBA, 0x5A, 0x17, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, UInt8(number >> 8 & 0xFF), UInt8(number & 0xFF)))
    }
}
