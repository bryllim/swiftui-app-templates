import Foundation

/// The session or break going on now.
///
/// It stores when things happened and never counts. How far it has got is worked out from the
/// time each time someone asks, so it is right after the app has been closed, the phone has been
/// off, or the person has flown to another time zone.
struct Running: Codable, Hashable, Sendable {
    enum Kind: Codable, Hashable, Sendable {
        case focus(Project.ID)
        case rest(isLong: Bool)
    }

    let id: UUID
    var kind: Kind
    var planned: TimeInterval
    var startedAt: Date
    private(set) var pausedAt: Date?
    /// Seconds spent in pauses that are over.
    private(set) var idle: TimeInterval = 0

    init(id: UUID = UUID(), kind: Kind, planned: TimeInterval, startedAt: Date) {
        self.id = id
        self.kind = kind
        self.planned = planned
        self.startedAt = startedAt
    }

    var isPaused: Bool { pausedAt != nil }

    var isRest: Bool {
        if case .rest = kind { return true }
        return false
    }

    /// Seconds given so far. Never negative, in case the clock is set back, and never more than planned.
    func elapsed(at now: Date) -> TimeInterval {
        min(max((pausedAt ?? now).timeIntervalSince(startedAt) - idle, 0), planned)
    }

    func remaining(at now: Date) -> TimeInterval { planned - elapsed(at: now) }

    /// The moment it will be over if nobody touches it. A paused one has no such moment.
    var endsAt: Date? { isPaused ? nil : startedAt.addingTimeInterval(planned + idle) }

    func isOver(at now: Date) -> Bool { elapsed(at: now) >= planned }

    mutating func pause(at now: Date) {
        guard pausedAt == nil, !isOver(at: now) else { return }
        // A clock set back must not put the pause before the start.
        pausedAt = max(now, startedAt.addingTimeInterval(idle))
    }

    mutating func resume(at now: Date) {
        guard let start = pausedAt else { return }
        idle += max(now.timeIntervalSince(start), 0)
        pausedAt = nil
    }

    /// What to keep of it, or nothing if it was a break or left no ring. One that ran out while the
    /// app was away ended when it ran out, not when the person came back.
    func session(endedAt now: Date) -> Session? {
        guard case .focus(let project) = kind else { return nil }
        let focused = elapsed(at: now)
        guard focused >= Session.shortestKept else { return nil }
        let end = isOver(at: now) ? startedAt.addingTimeInterval(planned + idle) : (pausedAt ?? max(now, startedAt))
        return Session(id: id, projectID: project, startedAt: startedAt, endedAt: end, focused: focused, planned: planned)
    }
}
