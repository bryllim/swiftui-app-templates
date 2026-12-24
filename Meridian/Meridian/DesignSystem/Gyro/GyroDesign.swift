import Foundation
import Gimbal
import simd

/// The instrument's drawings: which rings it has at which size, and what is cut into them.
///
/// Like type, it has optical sizes. At the size of an icon there are three stout rings and no engraving;
/// full size there are four thin ones with every graduation.
enum GyroDesign {
    enum OpticalSize: Int, Hashable, Sendable {
        case mark, small, full

        init(points: Double) { self = points < 56 ? .mark : (points < 150 ? .small : .full) }
    }

    static func instrument(_ state: GyroState, finish: Finish, size: OpticalSize, glow: Double) -> Instrument {
        let sun = simd_float3(Direction(state.sun))
        let legs = state.legs.map { Globe.Leg(from: simd_float3(Direction($0.from)), to: simd_float3(Direction($0.to)), isNext: $0.isNext) }
        let shares = [1, Float(state.booked), Float(state.papers), Float(state.packed)]
        let rings: [Ring]
        switch size {
        case .full:
            rings = [
                Ring(outer: 1, inner: 0.902, halfThickness: 0.024, bevel: 0.007,
                     scale: Scale(count: 144, long: 18, middle: 6, index: state.nextTime.map(Float.init)), engraving: hours),
                Ring(outer: 0.862, inner: 0.778, halfThickness: 0.022, bevel: 0.0065, scale: Scale(count: 120, long: 10, middle: 5, filled: shares[1]), engraving: booked),
                Ring(outer: 0.742, inner: 0.664, halfThickness: 0.02, bevel: 0.006, scale: Scale(count: 96, long: 8, middle: 4, filled: shares[2]), engraving: papers),
                Ring(outer: 0.632, inner: 0.56, halfThickness: 0.018, bevel: 0.0055, scale: Scale(count: 72, long: 6, middle: 3, filled: shares[3]), engraving: packed)
            ]
        case .small:
            rings = [
                Ring(outer: 1, inner: 0.885, halfThickness: 0.034, bevel: 0.011, scale: Scale(count: 72, long: 6, middle: 3, index: state.nextTime.map(Float.init))),
                Ring(outer: 0.845, inner: 0.745, halfThickness: 0.031, bevel: 0.0105, scale: Scale(count: 60, long: 5, middle: 5, filled: shares[1])),
                Ring(outer: 0.71, inner: 0.615, halfThickness: 0.029, bevel: 0.01, scale: Scale(count: 48, long: 4, middle: 4, filled: shares[2])),
                Ring(outer: 0.58, inner: 0.5, halfThickness: 0.026, bevel: 0.009, scale: Scale(count: 36, long: 3, middle: 3, filled: shares[3]))
            ]
        case .mark:
            rings = [
                Ring(outer: 1, inner: 0.84, halfThickness: 0.062, bevel: 0.03, scale: .plain),
                Ring(outer: 0.76, inner: 0.615, halfThickness: 0.056, bevel: 0.028, scale: .plain)
            ]
        }
        if let here = state.here {
            let close = [Ring(outer: 1, inner: 0.905, halfThickness: 0.026, bevel: 0.008,
                              scale: Scale(count: 144, long: 18, middle: 6, index: state.nextTime.map(Float.init)), engraving: hours),
                         Ring(outer: 0.87, inner: 0.838, halfThickness: 0.02, bevel: 0.0065, scale: .plain)]
            let globe = Globe(radius: 0.75, sun: sun, legs: legs, glow: Float(glow), here: simd_float3(Direction(here)))
            return Instrument(rings: close, globe: globe, finish: finish)
        }
        let radius: Float = switch size { case .full: 0.43; case .small: 0.39; case .mark: 0.4 }
        return Instrument(rings: rings, globe: Globe(radius: radius, sun: sun, legs: legs, glow: Float(glow), hasGrid: size != .mark), finish: finish)
    }

    // MARK: Engraving

    /// Twenty-four hours, one figure for every three.
    private static let hours = engraving((0..<8).map { Engraving.Label(String(format: "%02d", $0 * 3), at: Double($0) / 8) }, 0.902, 1)
    private static let booked = engraving(three("Booked"), 0.778, 0.862)
    private static let papers = engraving(three("Papers"), 0.664, 0.742)
    private static let packed = engraving(three("Packed"), 0.56, 0.632)

    /// Three times round, so that one is always the right way up.
    private static func three(_ word: String) -> [Engraving.Label] {
        (0..<3).map { Engraving.Label(word, at: Double($0) / 3 + 0.06) }
    }

    private static func engraving(_ labels: [Engraving.Label], _ inner: Double, _ outer: Double) -> Engraving {
        let width = outer - inner
        return Engraving(labels, band: (inner + width * 0.2)...(inner + width * 0.5), font: Typeface.medium.font(size: 20))
    }
}

extension simd_float3 {
    init(_ direction: Direction) { self.init(Float(direction.x), Float(direction.y), Float(direction.z)) }
}
