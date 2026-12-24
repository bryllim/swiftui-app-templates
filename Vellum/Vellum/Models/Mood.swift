import Foundation

/// The six moods a page can be kept in, each one a colour of light.
///
/// Every mood has a place on two axes, and choosing a mood means moving to that place. `x` runs from
/// unpleasant to pleasant, `y` from full of energy at the top to very little at the bottom.
enum Mood: String, CaseIterable, Codable, Sendable, Identifiable {
    case bright, tender, calm, clear, low, restless

    var id: String { rawValue }

    var name: String {
        switch self {
        case .bright: "Bright"
        case .tender: "Tender"
        case .calm: "Calm"
        case .clear: "Clear"
        case .low: "Low"
        case .restless: "Restless"
        }
    }

    /// The mood in terms of its two axes, for anyone who can't see where it sits.
    var meaning: String {
        switch self {
        case .bright: "Pleasant, lots of energy"
        case .tender: "Pleasant, moved by something"
        case .calm: "Pleasant, at rest"
        case .clear: "Even, neither one nor the other"
        case .low: "Unpleasant, little energy"
        case .restless: "Unpleasant, too much energy"
        }
    }

    var place: MapPoint {
        switch self {
        case .bright: MapPoint(x: 0.75, y: 0.17)
        case .tender: MapPoint(x: 0.85, y: 0.50)
        case .calm: MapPoint(x: 0.73, y: 0.83)
        case .clear: MapPoint(x: 0.46, y: 0.52)
        case .low: MapPoint(x: 0.20, y: 0.80)
        case .restless: MapPoint(x: 0.20, y: 0.20)
        }
    }

    /// Where the mood sits in a blend.
    var index: Int {
        switch self {
        case .bright: 0
        case .tender: 1
        case .calm: 2
        case .clear: 3
        case .low: 4
        case .restless: 5
        }
    }
}

struct MapPoint: Hashable, Sendable {
    var x: Double
    var y: Double

    func distance(to other: MapPoint) -> Double {
        ((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y)).squareRoot()
    }
}

/// How much of each mood is present. Colour and glass are both mixed from this, so they always agree.
struct MoodBlend: Hashable, Sendable {
    /// One share for each mood, in declaration order. They add up to one, except part-way through an animation.
    var shares: [Double]

    init(shares: [Double]) { self.shares = shares }

    init(_ mood: Mood) {
        shares = Array(repeating: 0, count: Mood.allCases.count)
        shares[mood.index] = 1
    }

    /// Inverse-distance weighting. The cube keeps a mood recognisable across most of its own
    /// neighbourhood and puts the mixtures in the gaps between moods.
    init(at point: MapPoint) {
        if let mood = Mood.allCases.first(where: { $0.place.distance(to: point) < 0.001 }) {
            self = MoodBlend(mood)
            return
        }
        let raw = Mood.allCases.map { 1 / pow($0.place.distance(to: point), 3) }
        let total = raw.reduce(0, +)
        self.init(shares: raw.map { $0 / total })
    }

    subscript(_ mood: Mood) -> Double { shares[mood.index] }

    /// The point on the map this blend stands for.
    var place: MapPoint {
        Mood.allCases.reduce(into: MapPoint(x: 0, y: 0)) { place, mood in
            place.x += mood.place.x * self[mood]
            place.y += mood.place.y * self[mood]
        }
    }

    /// The mood that would be chosen if the finger lifted now. Ties go to the first declared.
    var nearest: Mood {
        var best = Mood.bright
        for mood in Mood.allCases where self[mood] > self[best] { best = mood }
        return best
    }
}
