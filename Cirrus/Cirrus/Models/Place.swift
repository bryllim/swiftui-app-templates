import Foundation

/// Somewhere with weather. The time zone is kept by name, so daylight saving is always the zone's own.
struct Place: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var name: String
    var region: String
    var latitude: Double
    var longitude: Double
    var zone: String

    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .gmt }

    /// A calendar that counts days as they are counted there.
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
