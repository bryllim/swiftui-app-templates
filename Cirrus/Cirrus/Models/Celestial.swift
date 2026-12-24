import Foundation

/// A direction in the sky as seen from one spot. Degrees; azimuth runs clockwise from north.
struct Bearing: Equatable, Sendable {
    var azimuth: Double
    var height: Double
}

private extension Double {
    var radians: Double { self * .pi / 180 }
    var degrees: Double { self * 180 / .pi }
    /// The same angle between 0 and 360.
    var turned: Double { let r = truncatingRemainder(dividingBy: 360); return r < 0 ? r + 360 : r }
}

/// Where the sun and moon really are. The sun follows the equations NOAA uses for its solar calculator, good to
/// about a hundredth of a degree this century. The moon uses the largest terms of Meeus, good to about a third.
enum Celestial {
    /// Centuries since noon on January 1, 2000.
    private static func century(_ date: Date) -> Double {
        (date.timeIntervalSince1970 / 86_400 + 2_440_587.5 - 2_451_545) / 36_525
    }

    static func sun(at date: Date, latitude: Double, longitude: Double) -> Bearing {
        let t = century(date), s = solar(t)
        let up = bearing(t: t, ascension: s.ascension, declination: s.declination, latitude: latitude, longitude: longitude)
        return Bearing(azimuth: up.azimuth, height: up.height + refraction(up.height))
    }

    static func moon(at date: Date, latitude: Double, longitude: Double) -> Bearing {
        let t = century(date), m = lunar(t), tilt = obliquity(t)
        let l = m.longitude.radians, b = m.latitude.radians
        let ascension = atan2(sin(l) * cos(tilt) - tan(b) * sin(tilt), cos(l)).degrees
        let declination = asin(sin(b) * cos(tilt) + cos(b) * sin(tilt) * sin(l)).degrees
        var up = bearing(t: t, ascension: ascension, declination: declination, latitude: latitude, longitude: longitude)
        // The moon is near enough that standing on the surface, not at the centre, lowers it by up to a degree.
        up.height -= 0.95 * cos(up.height.radians)
        return up
    }

    /// How far the moon has gone from new, through full at 0.5, back to new at 1.
    static func moonPhase(at date: Date) -> Double {
        let t = century(date)
        return (lunar(t).longitude - solar(t).longitude).turned / 360
    }

    /// Share of the moon's face that is lit.
    static func moonlit(phase: Double) -> Double { (1 - cos(phase * 2 * .pi)) / 2 }

    /// Angle of the stars overhead, in degrees, for turning the star field with the hours.
    static func starTurn(at date: Date, longitude: Double) -> Double { sidereal(century(date), longitude) }

    // MARK: Workings

    private static func solar(_ t: Double) -> (longitude: Double, ascension: Double, declination: Double) {
        let mean = (280.46646 + t * (36_000.76983 + t * 0.0003032)).turned
        let anomaly = (357.52911 + t * (35_999.05029 - 0.0001537 * t)).radians
        let centre = sin(anomaly) * (1.914602 - t * (0.004817 + 0.000014 * t)) + sin(2 * anomaly) * (0.019993 - 0.000101 * t) + sin(3 * anomaly) * 0.000289
        let longitude = mean + centre - 0.00569 - 0.00478 * sin((125.04 - 1_934.136 * t).radians)
        let tilt = obliquity(t), l = longitude.radians
        return (longitude.turned, atan2(cos(tilt) * sin(l), cos(l)).degrees, asin(sin(tilt) * sin(l)).degrees)
    }

    private static func lunar(_ t: Double) -> (longitude: Double, latitude: Double) {
        let l = 218.3164477 + 481_267.88123421 * t
        let d = (297.8501921 + 445_267.1114034 * t).radians, m = (357.5291092 + 35_999.0502909 * t).radians
        let n = (134.9633964 + 477_198.8675055 * t).radians, f = (93.2720950 + 483_202.0175233 * t).radians
        let longitude = l + 6.288774 * sin(n) + 1.274027 * sin(2 * d - n) + 0.658314 * sin(2 * d) + 0.213618 * sin(2 * n)
            - 0.185116 * sin(m) - 0.114332 * sin(2 * f) + 0.058793 * sin(2 * d - 2 * n) + 0.057066 * sin(2 * d - m - n)
            + 0.053322 * sin(2 * d + n) + 0.045758 * sin(2 * d - m) - 0.040923 * sin(m - n) - 0.034720 * sin(d) - 0.030383 * sin(m + n)
        let latitude = 5.128122 * sin(f) + 0.280602 * sin(n + f) + 0.277693 * sin(n - f) + 0.173237 * sin(2 * d - f)
            + 0.055413 * sin(2 * d + f - n) + 0.046271 * sin(2 * d - f - n)
        return (longitude.turned, latitude)
    }

    private static func obliquity(_ t: Double) -> Double {
        (23.439291 - 0.0130042 * t + 0.00256 * cos((125.04 - 1_934.136 * t).radians)).radians
    }

    private static func sidereal(_ t: Double, _ longitude: Double) -> Double {
        (280.46061837 + 360.98564736629 * t * 36_525 + longitude).turned
    }

    private static func bearing(t: Double, ascension: Double, declination: Double, latitude: Double, longitude: Double) -> Bearing {
        let hour = (sidereal(t, longitude) - ascension).radians, d = declination.radians, p = latitude.radians
        let height = asin(sin(p) * sin(d) + cos(p) * cos(d) * cos(hour))
        let azimuth = atan2(-cos(d) * sin(hour), sin(d) * cos(p) - cos(d) * sin(p) * cos(hour))
        return Bearing(azimuth: azimuth.degrees.turned, height: height.degrees)
    }

    /// The air bends light, so the sun is seen a little above where it is. Half a degree at the horizon.
    private static func refraction(_ height: Double) -> Double {
        // The formula ends one degree down. From there it fades from the value it had, so the sun never hops at dawn.
        guard height > -1 else { return refraction(-0.999_999) * tan((-1.0).radians) / tan(height.radians) }
        guard height < 85 else { return 0 }
        return 1.02 / tan((height + 10.3 / (height + 5.11)).radians) / 60
    }
}

/// When the sun comes and goes on one day in one place.
struct SunTimes: Equatable, Sendable {
    /// Nil where the sun does not cross the horizon that day.
    var rise: Date?
    var set: Date?
    var highest: Date
    /// Seconds between them; a whole day under the midnight sun and none in polar night.
    var daylight: TimeInterval

    init(on day: Date, place: Place) {
        let calendar = place.calendar
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        func height(_ date: Date) -> Double { Celestial.sun(at: date, latitude: place.latitude, longitude: place.longitude).height }
        // The top edge touches the horizon while the centre is a quarter of a degree under it.
        let edge = -0.266
        let step: TimeInterval = 600
        var rise: Date?, set: Date?, best = (start, -91.0)
        var before = height(start), time = start
        let startsUp = before > edge
        while time < end {
            let next = min(time.addingTimeInterval(step), end), after = height(next)
            if after > best.1 { best = (next, after) }
            if before <= edge, after > edge { rise = Self.cross(time, next, edge, height) }
            if before > edge, after <= edge { set = Self.cross(time, next, edge, height) }
            (time, before) = (next, after)
        }
        self.rise = rise
        self.set = set
        highest = best.0
        daylight = switch (rise, set) {
        case let (rise?, set?): rise < set ? set.timeIntervalSince(rise) : end.timeIntervalSince(rise) + set.timeIntervalSince(start)
        case let (rise?, nil): end.timeIntervalSince(rise)
        case let (nil, set?): set.timeIntervalSince(start)
        case (nil, nil): startsUp ? end.timeIntervalSince(start) : 0
        }
    }

    private static func cross(_ a: Date, _ b: Date, _ edge: Double, _ height: (Date) -> Double) -> Date {
        var low = a, high = b
        let rising = height(b) > height(a)
        for _ in 0..<12 {
            let middle = low.addingTimeInterval(high.timeIntervalSince(low) / 2)
            if (height(middle) > edge) == rising { high = middle } else { low = middle }
        }
        return high
    }
}
