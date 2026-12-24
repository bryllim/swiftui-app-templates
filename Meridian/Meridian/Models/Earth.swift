import Foundation

/// A direction from the middle of the Earth: x through 0° 0°, y through 90° E, z through the north pole.
struct Direction: Hashable, Sendable {
    var x: Double, y: Double, z: Double

    init(x: Double, y: Double, z: Double) { (self.x, self.y, self.z) = (x, y, z) }

    init(_ point: GeoPoint) {
        let latitude = point.latitude * .pi / 180, longitude = point.longitude * .pi / 180
        self.init(x: cos(latitude) * cos(longitude), y: cos(latitude) * sin(longitude), z: sin(latitude))
    }

    var point: GeoPoint {
        GeoPoint(latitude: asin(min(max(z, -1), 1)) * 180 / .pi, longitude: atan2(y, x) * 180 / .pi)
    }

    func dot(_ other: Direction) -> Double { x * other.x + y * other.y + z * other.z }

    func cross(_ other: Direction) -> Direction {
        Direction(x: y * other.z - z * other.y, y: z * other.x - x * other.z, z: x * other.y - y * other.x)
    }

    var length: Double { dot(self).squareRoot() }
}

/// The shortest way between two places.
struct GreatCircle: Hashable, Sendable {
    /// Mean radius of the Earth.
    static let radius = 6_371.0088

    let from: GeoPoint
    let to: GeoPoint

    /// The angle between the two places, in radians. Written with an arctangent, which stays exact for
    /// places next to each other and for places on opposite sides.
    var angle: Double {
        let a = Direction(from), b = Direction(to)
        return atan2(a.cross(b).length, a.dot(b))
    }

    var kilometres: Double { angle * Self.radius }

    /// The place this share of the way along.
    func point(at share: Double) -> GeoPoint {
        let angle = angle
        guard angle > 1e-9 else { return from }
        let a = Direction(from), b = Direction(to)
        let p = sin((1 - share) * angle) / sin(angle), q = sin(share * angle) / sin(angle)
        return Direction(x: p * a.x + q * b.x, y: p * a.y + q * b.y, z: p * a.z + q * b.z).point
    }
}

/// Where the sun is overhead, and so which half of the Earth has day.
struct Sunlight: Hashable, Sendable {
    /// The point directly under the sun.
    let overhead: GeoPoint

    /// Good to about a hundredth of a degree this century, by the Astronomical Almanac's short formula.
    init(at date: Date) {
        let days = date.timeIntervalSince1970 / 86_400 + 2_440_587.5 - 2_451_545
        let radians = Double.pi / 180
        let mean = (280.460 + 0.9856474 * days) * radians, anomaly = (357.528 + 0.9856003 * days) * radians
        let longitude = mean + (1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly)) * radians
        let tilt = (23.439 - 0.0000004 * days) * radians
        let ascension = atan2(cos(tilt) * sin(longitude), cos(longitude)), declination = asin(sin(tilt) * sin(longitude))
        let sidereal = (18.697374558 + 24.06570982441908 * days) * 15 * radians
        var east = (ascension - sidereal) / radians
        east -= (east / 360).rounded() * 360
        overhead = GeoPoint(latitude: declination / radians, longitude: east)
    }

    /// How high the sun stands at a place, in degrees. Below nought it has set.
    func altitude(at point: GeoPoint) -> Double {
        asin(min(max(Direction(point).dot(Direction(overhead)), -1), 1)) * 180 / .pi
    }

    /// 1 in daylight, 0 in full night, and the hours of dusk and dawn between.
    func daylight(at point: GeoPoint) -> Double {
        let share = min(max((altitude(at: point) + 8) / 10, 0), 1)
        return share * share * (3 - 2 * share)
    }
}
