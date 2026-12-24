import Foundation

/// Decides when a card comes back.
///
/// Long intervals come from FSRS (see `Memory`). Around it are the things a formula does not cover: a couple of
/// steps minutes apart while a card is brand new or has just been forgotten, a little spread so that cards learned
/// together do not come back together for ever, and a ceiling.
struct Scheduler: Sendable {
    /// The chance of remembering that a review is timed for.
    var retention = 0.9
    var learningSteps: [TimeInterval] = [60, 600]
    var relearningSteps: [TimeInterval] = [600]
    var longestInterval = 365
    /// Off in tests that compare against worked examples.
    var spreadsReviews = true

    /// How long until a card is seen again.
    enum Wait: Hashable, Sendable {
        case minutes(Int)
        case days(Int)
    }

    func answer(_ card: Card, _ grade: Grade, at now: Date, clock: DayClock) -> Card {
        let today = clock.day(at: now)
        var next = card
        // Real days, not planned ones: a card remembered two weeks late has proved more than one remembered on time.
        next.memory = card.memory.map { $0.answered(grade, after: max(0, today - (card.lastAnswered ?? today))) } ?? Memory(first: grade)
        next.lastAnswered = today
        next.answers += 1

        switch card.stage {
        case .new:
            next.stage = learn(next, grade, step: 0, steps: learningSteps, isAgain: false, now: now, today: today)
        case .learning(let step, _):
            next.stage = learn(next, grade, step: step, steps: learningSteps, isAgain: false, now: now, today: today)
        case .relearning(let step, _):
            next.stage = learn(next, grade, step: step, steps: relearningSteps, isAgain: true, now: now, today: today)
        case .review:
            if grade == .again {
                next.lapses += 1
                next.stage = learn(next, .again, step: 0, steps: relearningSteps, isAgain: true, now: now, today: today)
            } else {
                next.stage = .review(due: today + days(for: next, grade: grade, before: card))
            }
        }
        return next
    }

    /// What each answer would lead to, to be printed under it.
    func waits(for card: Card, at now: Date, clock: DayClock) -> [Grade: Wait] {
        let today = clock.day(at: now)
        return Dictionary(uniqueKeysWithValues: Grade.allCases.map { grade in
            switch answer(card, grade, at: now, clock: clock).stage {
            case .new: (grade, .minutes(0))
            case .learning(_, let due), .relearning(_, let due): (grade, .minutes(Int((due.timeIntervalSince(now) / 60).rounded())))
            case .review(let due): (grade, .days(due - today))
            }
        })
    }

    private func learn(_ card: Card, _ grade: Grade, step: Int, steps: [TimeInterval], isAgain: Bool, now: Date, today: Day) -> Card.Stage {
        func wait(_ step: Int, _ seconds: TimeInterval) -> Card.Stage {
            let due = now.addingTimeInterval(seconds)
            return isAgain ? .relearning(step: step, due: due) : .learning(step: step, due: due)
        }
        let isLast = step + 1 >= steps.count
        switch grade {
        case .again where !steps.isEmpty:
            return wait(0, steps[0])
        case .hard where step < steps.count:
            // Between this step and the next, or half as long again when there is no next.
            return wait(step, isLast ? steps[step] * 1.5 : (steps[step] + steps[step + 1]) / 2)
        case .good where !isLast:
            return wait(step + 1, steps[step + 1])
        default:
            return .review(due: today + days(for: card, grade: grade, before: nil))
        }
    }

    /// Whole days to wait, at least one. A better answer always waits at least a day longer than a worse one.
    private func days(for card: Card, grade: Grade, before: Card?) -> Int {
        guard let memory = card.memory else { return 1 }
        var days = max(1, Int(spread(memory.interval(for: retention), card: card).rounded()))
        if let before, let last = before.memory, grade.rawValue > Grade.hard.rawValue {
            let lower = Grade(rawValue: grade.rawValue - 1) ?? .hard
            let elapsed = max(0, (card.lastAnswered ?? Day(number: 0)) - (before.lastAnswered ?? card.lastAnswered ?? Day(number: 0)))
            var other = before
            other.memory = last.answered(lower, after: elapsed)
            days = max(days, self.days(for: other, grade: lower, before: before) + 1)
        }
        return min(days, longestInterval)
    }

    /// Moves an interval by a few per cent. The amount depends only on the card and how often it has been answered,
    /// so the number under a button is the number you get.
    private func spread(_ interval: Double, card: Card) -> Double {
        guard spreadsReviews, interval >= 2.5 else { return interval }
        var reach = 1.0
        for (from, to, share) in [(2.5, 7.0, 0.15), (7.0, 20.0, 0.1), (20.0, .infinity, 0.05)] {
            reach += share * max(0, min(interval, to) - from)
        }
        let bytes = card.id.uuid
        var chance = Xorshift(seed: UInt64(bytes.0) << 24 | UInt64(bytes.5) << 16 | UInt64(bytes.10) << 8 | UInt64(bytes.15) + 1)
        for _ in 0...(card.answers % 7) { _ = chance.next() }
        return interval + (chance.next() * 2 - 1) * reach
    }
}

/// A repeatable random sequence, so anything generated comes out the same every time.
struct Xorshift: Sendable {
    private var state: UInt64

    init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9 : seed }

    /// 0 up to 1.
    mutating func next() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state >> 11) / Double(1 << 53)
    }
}
