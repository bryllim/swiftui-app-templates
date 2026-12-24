import Foundation

/// A rest period described by two dates. Nothing counts down: every reading is worked out from the current
/// time, so it is right after backgrounding, a relaunch, or an hour with the phone locked.
struct RestTimer: Codable, Hashable, Sendable {
    private(set) var startedAt: Date
    private(set) var endsAt: Date

    init(startedAt: Date, duration: TimeInterval) {
        self.startedAt = startedAt
        endsAt = startedAt.addingTimeInterval(max(0, duration))
    }

    var duration: TimeInterval { endsAt.timeIntervalSince(startedAt) }

    func remaining(at now: Date) -> TimeInterval {
        min(max(0, endsAt.timeIntervalSince(now)), duration)
    }

    func isOver(at now: Date) -> Bool { now >= endsAt }

    /// 1 when the rest starts, 0 when it is done.
    func fractionLeft(at now: Date) -> Double {
        duration > 0 ? remaining(at: now) / duration : 0
    }

    /// Whole seconds as a person counts them: 1:30 shows for its full first second and 0 only at the end.
    func secondsShown(at now: Date) -> Int { Int(remaining(at: now).rounded(.up)) }

    /// Moves the finish. Never earlier than now, and never more left than the display can show.
    mutating func extend(by seconds: TimeInterval, now: Date) {
        let left = min(max(0, remaining(at: now) + seconds), RoutineItem.restRange.upperBound)
        endsAt = now.addingTimeInterval(left)
        startedAt = min(startedAt, endsAt)
    }
}

enum DurationFormat {
    /// "1:05", "0:45", "12:00".
    static func clock(_ seconds: Int) -> String {
        "\(seconds / 60):" + String(format: "%02d", seconds % 60)
    }

    /// "52 min", "1 h 4 min", "under a minute".
    static func words(_ interval: TimeInterval) -> String {
        let minutes = Int((interval / 60).rounded())
        if minutes < 1 { return "under a minute" }
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    /// For VoiceOver: "1 minute 30 seconds".
    static func spoken(_ seconds: Int) -> String {
        let minutes = seconds / 60, rest = seconds % 60
        var parts: [String] = []
        if minutes > 0 { parts.append(minutes == 1 ? "1 minute" : "\(minutes) minutes") }
        if rest > 0 || minutes == 0 { parts.append(rest == 1 ? "1 second" : "\(rest) seconds") }
        return parts.joined(separator: " ")
    }
}
