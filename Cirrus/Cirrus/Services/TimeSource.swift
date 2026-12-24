import Foundation

/// Where "now" comes from. Injected so tests and previews can stand at any hour of any year.
protocol TimeSource: Sendable {
    var now: Date { get }
}

struct SystemTime: TimeSource {
    var now: Date { Date() }
}

struct FixedTime: TimeSource {
    var now: Date
}
