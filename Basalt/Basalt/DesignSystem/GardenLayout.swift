import CoreGraphics

/// Where every stone in the garden lies. Plain arithmetic, so the pictures, the touches and the tests
/// all agree on it.
struct GardenLayout: Hashable, Sendable {
    /// A stone, how big it is and how far its rings go.
    struct Place: Identifiable, Hashable, Sendable {
        var stone: GardenStone
        var centre: CGPoint
        var radius: CGFloat
        var rings: Int
        /// From the middle of the stone to the outside of its last ring.
        var reach: CGFloat
        var id: Session.ID { stone.id }
    }

    /// One stretch of the strip.
    struct Plot: Identifiable, Hashable, Sendable {
        var stretch: Stretch
        /// From the top of the strip. Older days never move, so their pictures stay good when a day is added.
        var top: CGFloat
        var height: CGFloat
        var places: [Place]
        var id: Day { stretch.id }
    }

    var plots: [Plot]

    static let spacing: CGFloat = 4.4
    static let minutesPerRing = 5
    /// Bare sand between a stone and its first ring.
    static let margin: CGFloat = 5

    /// The size of a stone goes by its area, so one twice as long looks twice as big.
    static func radius(minutes: Int) -> CGFloat { max(2.7 * CGFloat(max(minutes, 1)).squareRoot(), 7) }
    static func rings(minutes: Int) -> Int { max((minutes + minutesPerRing / 2) / minutesPerRing, 1) }

    /// How wide a date may be when set at `size`. An estimate that errs on the wide side, since text can't be
    /// measured here: Latin letters by their average, and letters of other scripts as full squares.
    static func width(ofDate date: String, size: CGFloat) -> CGFloat {
        date.unicodeScalars.reduce(0) { $0 + ($1.value < 0x250 ? 0.6 : 1) } * size
    }

    /// - Parameters:
    ///   - label: The room a day's date needs in its upper left corner.
    ///   - quiet: How tall a stretch without stones is.
    init(_ strip: [Stretch], width: CGFloat, label: (Stretch) -> CGSize, quiet: CGFloat, today: Day, emptyToday: CGFloat) {
        var top: CGFloat = 0
        plots = strip.map { stretch in
            let label = label(stretch)
            let places = Self.places(stretch.stones, width: width, label: label)
            let foot = places.map { $0.centre.y + $0.reach + 20 }.max() ?? 0
            let height = stretch.stones.isEmpty ? (stretch.first == today ? emptyToday : quiet) : max(foot, label.height + 24)
            defer { top += height.rounded(.up) }
            return Plot(stretch: stretch, top: top, height: height.rounded(.up), places: places)
        }
    }

    /// Lays stones down one after another, each as high up as it fits. Rings may meet, as they do in a real
    /// garden, but never by more than a little.
    private static func places(_ stones: [GardenStone], width: CGFloat, label: CGSize) -> [Place] {
        // Which side of the path each stone leans to, so that a day winds down the sand.
        let lean: [CGFloat] = [0.74, 0.30, 0.60, 0.22, 0.78, 0.45]
        var laid: [Place] = []
        for (index, stone) in stones.enumerated() {
            let radius = radius(minutes: stone.session.minutes), rings = rings(minutes: stone.session.minutes)
            let reach = radius + margin + CGFloat(rings) * spacing
            let low = min(reach + 8, width / 2), high = max(width - reach - 8, width / 2)
            let wanted = width * lean[(index + stone.session.minutes / 10) % lean.count]
            var best = CGPoint(x: width / 2, y: .greatestFiniteMagnitude), bestScore = CGFloat.greatestFiniteMagnitude
            for step in 0...24 {
                let x = low + (high - low) * CGFloat(step) / 24
                let y = lowest(x, reach: reach, under: laid, label: label)
                let score = y + abs(x - wanted) * 0.45
                if score < bestScore { (best, bestScore) = (CGPoint(x: x, y: y), score) }
            }
            laid.append(Place(stone: stone, centre: best, radius: radius, rings: rings, reach: reach))
        }
        return laid
    }

    /// The highest a stone can lie at `x` without covering the date or another stone's rings.
    private static func lowest(_ x: CGFloat, reach: CGFloat, under laid: [Place], label: CGSize) -> CGFloat {
        var y = reach + (x - reach < label.width ? label.height : 10)
        // Later in the day is never far above earlier.
        if let last = laid.last { y = max(y, last.centre.y - last.reach * 0.5) }
        var hasMoved = true
        while hasMoved {
            hasMoved = false
            for other in laid {
                let apart = (reach + other.reach) * 0.9, dx = x - other.centre.x
                guard abs(dx) < apart else { continue }
                let clear = other.centre.y + (apart * apart - dx * dx).squareRoot()
                if y < clear - 0.5, y > other.centre.y * 2 - clear { (y, hasMoved) = (clear, true) }
            }
        }
        return y
    }
}
