import SwiftUI

/// The time left, or the length being set. One view for both, so the figures never move when a session
/// starts: they only begin to change.
struct TimeText: View {
    var size: CGFloat
    var minutes: Int
    var running: Running?
    var time: any TimeSource

    @Environment(\.palette) private var palette

    var body: some View {
        Group {
            if let running {
                TimelineView(CountdownSchedule(endsAt: running.endsAt.map { $0.addingTimeInterval(Date().timeIntervalSince(time.now)) })) { _ in
                    figures(Wording.countdown(running.remaining(at: time.now)))
                }
            } else {
                figures(Wording.countdown(Double(minutes) * 60))
            }
        }
        .foregroundStyle(running?.isPaused == true ? palette.textQuiet.color : palette.text.color)
        .accessibilityHidden(true)
    }

    private func figures(_ text: String) -> some View {
        Text(text).timeStyle(size: size).layOnSand(palette, depth: 2.4)
    }
}

/// Ticks when the figures change and at no other time: on each whole second before the end.
private struct CountdownSchedule: TimelineSchedule {
    /// `nil` while paused, when nothing changes.
    var endsAt: Date?

    func entries(from start: Date, mode: Mode) -> AnyIterator<Date> {
        guard let endsAt else { return AnyIterator([start].makeIterator()) }
        var left = max(endsAt.timeIntervalSince(start), 0).rounded(.down)
        var isFirst = true
        return AnyIterator {
            if isFirst {
                isFirst = false
                return start
            }
            guard left >= 0 else { return nil }
            defer { left -= 1 }
            return endsAt.addingTimeInterval(-left)
        }
    }
}
