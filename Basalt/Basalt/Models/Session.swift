import Foundation

/// A stretch of focus that is over.
struct Session: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var projectID: Project.ID
    var startedAt: Date
    /// When it stopped, pauses included.
    var endedAt: Date
    /// Seconds of attention, pauses left out.
    var focused: TimeInterval
    /// Seconds it was meant to last.
    var planned: TimeInterval
    /// What the person wrote about it, if anything.
    var note: String

    init(id: UUID = UUID(), projectID: Project.ID, startedAt: Date, endedAt: Date, focused: TimeInterval, planned: TimeInterval, note: String = "") {
        self.id = id
        self.projectID = projectID
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.focused = focused
        self.planned = planned
        self.note = note
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        projectID = try container.decode(Project.ID.self, forKey: .projectID)
        startedAt = try container.decode(Date.self, forKey: .startedAt)
        endedAt = try container.decode(Date.self, forKey: .endedAt)
        focused = try container.decode(TimeInterval.self, forKey: .focused)
        planned = try container.decode(TimeInterval.self, forKey: .planned)
        // Added after the first gardens were saved, so an older one still opens.
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
    }

    /// Whole minutes, which is also how many rings it left.
    var minutes: Int { Int(focused / 60) }

    /// It ran for as long as it was meant to. Only full sessions count towards a streak or a long break.
    var isFull: Bool { focused >= planned }

    /// Less than one ring leaves nothing in the sand, so it is not kept.
    static let shortestKept: TimeInterval = 60

    private var paused: TimeInterval { max(endedAt.timeIntervalSince(startedAt) - focused, 0) }

    /// The same session at another length. Its pauses stay as long as they were, so it ends earlier or
    /// later by the difference. Whether it was full is judged again against what was planned.
    func corrected(minutes: Int) -> Session {
        guard minutes != self.minutes else { return self }
        var copy = self
        copy.focused = Double(max(minutes, 1)) * 60
        copy.endedAt = startedAt.addingTimeInterval(copy.focused + paused)
        return copy
    }

    /// The most minutes it can be corrected to: no longer than the dial allows, and not into the future.
    func longest(at now: Date) -> Int {
        let sinceStart = Int((now.timeIntervalSince(startedAt) - paused) / 60)
        return max(min(sinceStart, MinuteDial.range.upperBound), minutes, 1)
    }

    /// The lengths it can be corrected to, in the steps the settings use. Its own is always one of them, so it can be put back.
    func lengths(at now: Date) -> [Int] {
        let longest = longest(at: now)
        return Set(BasaltSettings.focusChoices.filter { $0 <= longest } + [minutes]).sorted()
    }
}
