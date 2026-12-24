import Foundation

/// The places a new copy of the app starts with. Between them they show every kind of weather, whatever the season:
/// the one with snow is whichever of two is having its winter.
enum SamplePlaces {
    static let lisbon = Place(id: "lisbon", name: "Lisbon", region: "Portugal", latitude: 38.7223, longitude: -9.1393, zone: "Europe/Lisbon")
    static let singapore = Place(id: "singapore", name: "Singapore", region: "Singapore", latitude: 1.3521, longitude: 103.8198, zone: "Asia/Singapore")
    static let reykjavik = Place(id: "reykjavik", name: "Reykjavík", region: "Iceland", latitude: 64.1466, longitude: -21.9426, zone: "Atlantic/Reykjavik")
    static let ushuaia = Place(id: "ushuaia", name: "Ushuaia", region: "Argentina", latitude: -54.8019, longitude: -68.3030, zone: "America/Argentina/Ushuaia")
    static let sanFrancisco = Place(id: "san-francisco", name: "San Francisco", region: "California, United States", latitude: 37.7749, longitude: -122.4194, zone: "America/Los_Angeles")
    static let capeTown = Place(id: "cape-town", name: "Cape Town", region: "South Africa", latitude: -33.9249, longitude: 18.4241, zone: "Africa/Johannesburg")

    static let known = [lisbon, singapore, reykjavik, ushuaia, sanFrancisco, capeTown]

    static func all(on date: Date) -> [Place] {
        let isNorthernSummer = (4...10).contains(lisbon.calendar.component(.month, from: date))
        return [lisbon, singapore, isNorthernSummer ? ushuaia : reykjavik, sanFrancisco, capeTown]
    }
}
