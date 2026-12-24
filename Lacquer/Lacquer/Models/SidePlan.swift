import Foundation

/// Where each track lies on a side, as distances from the spindle with the rim at 1.
///
/// A groove winds inwards at a steady rate, so distance stands for time: that is why the arm can
/// show where you are, and why dropping it somewhere is the same as seeking.
struct SidePlan: Sendable, Hashable {
    struct Band: Sendable, Hashable {
        var track: Track.ID
        var seconds: Double
        var outer: Double
        var inner: Double
    }

    struct Place: Sendable, Hashable {
        var track: Track.ID
        var seconds: Double
    }

    let bands: [Band]

    static let outermost = 0.955
    /// The music never comes closer to the label than this.
    static let innermost = 0.43
    /// The smooth ring between two tracks.
    static let gap = 0.011
    /// How far in one minute winds at the usual pitch. A long side is cut finer to fit.
    static let usualPitch = 0.066

    init(_ tracks: [Track]) { self.init(lengths: tracks.map { ($0.id, $0.seconds) }) }

    init(lengths: [(id: Track.ID, seconds: Double)]) {
        let total = lengths.reduce(0) { $0 + max($1.seconds, 0) }
        guard total > 0 else { bands = []; return }
        let gaps = Double(lengths.count - 1) * Self.gap
        let room = min(Self.outermost - Self.innermost - gaps, total / 60 * Self.usualPitch)
        var edge = Self.outermost
        bands = lengths.map { id, seconds in
            let width = room * max(seconds, 0) / total
            defer { edge -= width + Self.gap }
            return Band(track: id, seconds: seconds, outer: edge, inner: edge - width)
        }
    }

    /// How far out the needle sits at a moment in a track.
    func radius(of place: Place) -> Double {
        guard let band = bands.first(where: { $0.track == place.track }) else { return Self.outermost }
        let part = band.seconds > 0 ? min(max(place.seconds / band.seconds, 0), 1) : 0
        return band.outer + (band.inner - band.outer) * part
    }

    /// What is under the needle. In a gap that is the start of the next track in, and past either end it is the nearest music.
    func place(at radius: Double) -> Place? {
        guard let first = bands.first, let last = bands.last else { return nil }
        if radius >= first.outer { return Place(track: first.track, seconds: 0) }
        for band in bands {
            if radius > band.outer { return Place(track: band.track, seconds: 0) }
            if radius >= band.inner {
                let width = band.outer - band.inner
                return Place(track: band.track, seconds: width > 0 ? (band.outer - radius) / width * band.seconds : 0)
            }
        }
        return Place(track: last.track, seconds: last.seconds)
    }
}
