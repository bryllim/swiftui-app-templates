import Foundation

/// What the scheduler believes about one card, after FSRS version 5.
///
/// `stability` is the number of days until the chance of remembering falls to nine in ten. `difficulty` runs from
/// 1 to 10 and slows down how fast stability grows. The chance of remembering right now follows from both and from
/// how long it has really been, which is what keeps late reviews honest.
struct Memory: Hashable, Codable, Sendable {
    var stability: Double
    var difficulty: Double

    private static let decay = -0.5
    private static let factor = 19.0 / 81.0

    /// The chance of remembering after this many days, from 1 down towards 0.
    func retrievability(after days: Double) -> Double {
        pow(1 + Self.factor * max(0, days) / stability, Self.decay)
    }

    /// Days until the chance of remembering has fallen to `retention`.
    func interval(for retention: Double) -> Double {
        stability / Self.factor * (pow(retention, 1 / Self.decay) - 1)
    }
}

extension Memory {
    /// The default weights of FSRS-5. These and the formulas below were read against the source of py-fsrs 4.1.1, and
    /// are the same. The two programs were not run side by side. The README lists where Facet differs.
    ///
    /// Put in weights fitted to your own reviews if you have them.
    static let weights: [Double] = [
        0.402_55, 1.183_85, 3.173, 15.691_05, 7.194_9, 0.534_5, 1.460_4, 0.004_6, 1.545_75, 0.119_2, 1.019_25,
        1.939_5, 0.11, 0.296_05, 2.269_8, 0.231_5, 2.989_8, 0.516_55, 0.662_1
    ]

    /// The first time a card is ever answered.
    init(first grade: Grade) {
        stability = Self.weights[grade.rawValue - 1]
        difficulty = Self.startingDifficulty(grade)
    }

    /// The card answered again, this many whole days after the last time.
    func answered(_ grade: Grade, after days: Int) -> Memory {
        let w = Self.weights, g = Double(grade.rawValue)
        var next = self
        if days < 1 {
            // Seen twice in a day: a small nudge, because nothing has had time to be forgotten.
            next.stability = stability * exp(w[17] * (g - 3 + w[18]))
        } else {
            let recall = retrievability(after: Double(days))
            if grade == .again {
                let kept = w[11] * pow(difficulty, -w[12]) * (pow(stability + 1, w[13]) - 1) * exp(w[14] * (1 - recall))
                // Never more than forgetting it and getting it right again on the same day would leave.
                next.stability = min(kept, stability / exp(w[17] * w[18]))
            } else {
                let bonus = grade == .hard ? w[15] : grade == .easy ? w[16] : 1
                next.stability = stability * (1 + exp(w[8]) * (11 - difficulty) * pow(stability, -w[9])
                    * (exp(w[10] * (1 - recall)) - 1) * bonus)
            }
        }
        next.stability = min(max(next.stability, 0.01), 36_500)
        // Difficulty moves less the nearer it is to ten, and drifts back towards where an easy card starts.
        let moved = difficulty - w[6] * (g - 3) * (10 - difficulty) / 9
        next.difficulty = Self.clamped(w[7] * Self.startingDifficulty(.easy) + (1 - w[7]) * moved)
        return next
    }

    private static func startingDifficulty(_ grade: Grade) -> Double {
        clamped(weights[4] - exp(weights[5] * Double(grade.rawValue - 1)) + 1)
    }

    private static func clamped(_ value: Double) -> Double { min(max(value, 1), 10) }
}
