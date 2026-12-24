import Foundation

/// Somewhere on Earth, in degrees.
struct GeoPoint: Hashable, Codable, Sendable {
    var latitude: Double
    var longitude: Double
}

/// A city or an airport, with where it really is and the clock it keeps.
struct Place: Identifiable, Hashable, Sendable {
    /// An airport's three letters, or a city's short name.
    let id: String
    var name: String
    var city: String
    var country: String
    var point: GeoPoint
    var zoneID: String

    var isAirport: Bool { id.count == 3 && id == id.uppercased() }
    var zone: TimeZone { TimeZone(identifier: zoneID) ?? .gmt }
    /// What to call it in a line of text: `LHR` for an airport, `Kyoto` for a city.
    var shortName: String { isAirport ? id : name }
}

/// Every place the app knows. Nothing is looked up over a network.
enum Atlas {
    static let places: [Place] = (AtlasEntries.airports + "\n" + AtlasEntries.cities).split(separator: "\n").compactMap(place)
    private static let byID = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    static func place(_ id: String?) -> Place? { id.flatMap { byID[$0] } }

    /// Places whose code, name, city or country begins a word with what was typed. Codes come first.
    static func search(_ text: String) -> [Place] {
        let wanted = plain(text)
        guard !wanted.isEmpty else { return [] }
        let exact = places.filter { plain($0.id) == wanted && $0.isAirport }
        let rest = places.filter { place in
            !exact.contains(place) && [place.id, place.name, place.city, place.country].contains { field in
                let field = plain(field)
                return field.hasPrefix(wanted) || field.contains(" " + wanted)
            }
        }
        return exact + rest
    }

    private static func plain(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).trimmingCharacters(in: .whitespaces)
    }

    private static func place(_ line: Substring) -> Place? {
        let parts = line.split(separator: "|").map(String.init)
        guard parts.count == 7, let latitude = Double(parts[4]), let longitude = Double(parts[5]) else { return nil }
        return Place(id: parts[0].trimmingCharacters(in: .whitespaces), name: parts[1], city: parts[2], country: parts[3],
                     point: GeoPoint(latitude: latitude, longitude: longitude), zoneID: parts[6])
    }
}
