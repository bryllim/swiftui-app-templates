import Foundation

/// The room a record is photographed in: where the lamps are and where the camera stands.
/// Lengths are in record radii. x runs right, y runs down the picture, z runs towards the camera.
public struct Studio: Sendable, Hashable {
    public enum Hour: Sendable, Hashable { case day, night }
    public enum View: Sendable, Hashable {
        /// Lying on the deck, seen from above.
        case deck
        /// Standing on the shelf, seen from the front, with a window behind it.
        case shelf
    }

    public var hour: Hour
    public var view: View

    public init(_ view: View, _ hour: Hour) { (self.view, self.hour) = (view, hour) }

    struct Lamp {
        var place: SIMD3<Float>
        var colour: Colour
        /// How wide the lamp looks from the record: a softbox is wide, a bare tube is narrow.
        var spread: Float
    }

    var eye: SIMD3<Float> { view == .deck ? [0.25, 0.9, 5.2] : [0, -0.5, 6] }

    var lamps: [Lamp] {
        switch (view, hour) {
        case (.deck, .day):
            [Lamp(place: [-2.6, -3.0, 3.4], colour: [1.00, 1.00, 1.00] * 0.30, spread: 0.13),
             Lamp(place: [3.6, -1.2, 2.2], colour: [0.94, 0.97, 1.00] * 0.16, spread: 0.045),
             Lamp(place: [0.6, 4.4, 2.0], colour: [1.00, 0.98, 0.95] * 0.05, spread: 0.09)]
        case (.deck, .night):
            [Lamp(place: [-2.6, -3.0, 3.4], colour: [1.00, 0.99, 0.97] * 0.20, spread: 0.085),
             Lamp(place: [3.6, -1.2, 2.2], colour: [0.90, 0.95, 1.00] * 0.10, spread: 0.035),
             Lamp(place: [0.6, 4.4, 2.0], colour: [1.00, 0.98, 0.95] * 0.02, spread: 0.09)]
        case (.shelf, .day):
            [Lamp(place: [-3.2, -2.6, 3.0], colour: [1.00, 1.00, 1.00] * 0.34, spread: 0.15),
             Lamp(place: [2.6, -3.4, 2.0], colour: [0.94, 0.97, 1.00] * 0.22, spread: 0.05)]
        case (.shelf, .night):
            [Lamp(place: [-3.2, -2.6, 3.0], colour: [1.00, 0.99, 0.97] * 0.22, spread: 0.10),
             Lamp(place: [2.6, -3.4, 2.0], colour: [0.90, 0.95, 1.00] * 0.16, spread: 0.04)]
        }
    }

    /// Which way light leaves the record, seen in the picture. The rim glows on this side.
    var away: SIMD2<Float> { view == .deck ? [0.66, 0.75] : [0.6, 0.8] }
}
