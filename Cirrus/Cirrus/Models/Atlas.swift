import Foundation

/// What the app remembers: the places someone follows, which one is open, and how they like their numbers.
struct Atlas: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version = currentVersion
    var places: [Place] = []
    /// The place on the home screen. When it is gone the first one takes over.
    var openID: Place.ID?
    var units = Units()

    var open: Place? { places.first { $0.id == openID } ?? places.first }
}
