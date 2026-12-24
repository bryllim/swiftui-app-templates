import Foundation

/// Written weather for the first few places, so that a new copy of the app has something to show: a day of broken cloud
/// with a good sunset, rain tomorrow, and somewhere each for storm, snow, fog and a clear sky.
///
/// It is told by the clock of the place and always starts today. After two days it hands over to the generated weather.
struct SampleStory {
    /// The sky at an hour counted from midnight today.
    struct Scene {
        var hour: Double
        var cloud: Double
        var rain = 0.0
        var fog = 0.0
    }

    var scenes: [Scene]
    /// The temperature keeps close to these bounds while the story lasts: snow needs frost, fog comes off a cool sea and
    /// thunder needs heat.
    var warmth: ClosedRange<Double>?

    /// Hours over which generated weather takes the story's place.
    private static let handover = 48.0...60.0

    static func of(_ id: Place.ID) -> SampleStory? {
        switch id {
        case "lisbon":
            SampleStory(scenes: [Scene(hour: -24, cloud: 0.40), Scene(hour: 0, cloud: 0.42), Scene(hour: 5, cloud: 0.50), Scene(hour: 9, cloud: 0.71), Scene(hour: 16, cloud: 0.73),
                                 Scene(hour: 19, cloud: 0.62), Scene(hour: 22, cloud: 0.46), Scene(hour: 27, cloud: 0.50), Scene(hour: 31, cloud: 0.74), Scene(hour: 34, cloud: 0.95),
                                 Scene(hour: 35, cloud: 1, rain: 0.5), Scene(hour: 38, cloud: 1, rain: 2.9), Scene(hour: 41, cloud: 1, rain: 1.6), Scene(hour: 43, cloud: 0.94),
                                 Scene(hour: 47, cloud: 0.55), Scene(hour: 60, cloud: 0.45)])
        case "singapore":
            SampleStory(scenes: [Scene(hour: -24, cloud: 0.6), Scene(hour: -3, cloud: 0.95), Scene(hour: -1, cloud: 1, rain: 4.4), Scene(hour: 14, cloud: 1, rain: 7.2), Scene(hour: 25, cloud: 1, rain: 4.4),
                                 Scene(hour: 27, cloud: 0.95), Scene(hour: 32, cloud: 0.55), Scene(hour: 60, cloud: 0.5)], warmth: 24...29)
        case "reykjavik", "ushuaia":
            SampleStory(scenes: [Scene(hour: -24, cloud: 0.7), Scene(hour: -4, cloud: 1, rain: 0.6), Scene(hour: 11, cloud: 1, rain: 2.0), Scene(hour: 26, cloud: 1, rain: 1.0),
                                 Scene(hour: 29, cloud: 0.92), Scene(hour: 40, cloud: 0.4), Scene(hour: 60, cloud: 0.4)], warmth: -5 ... -1.5)
        case "san-francisco":
            SampleStory(scenes: [Scene(hour: -24, cloud: 0.4, fog: 0.6), Scene(hour: 6, cloud: 0.4, fog: 0.97), Scene(hour: 14, cloud: 0.4, fog: 0.80), Scene(hour: 25, cloud: 0.4, fog: 0.96),
                                 Scene(hour: 36, cloud: 0.3, fog: 0.05), Scene(hour: 60, cloud: 0.3)], warmth: 10...14)
        case "cape-town": SampleStory(scenes: [Scene(hour: -24, cloud: 0.05), Scene(hour: 40, cloud: 0.10), Scene(hour: 60, cloud: 0.3)])
        default: nil
        }
    }

    /// How much of the weather is the story's at an hour, 0...1.
    func share(at hour: Double) -> Double {
        let t = (hour - Self.handover.lowerBound) / (Self.handover.upperBound - Self.handover.lowerBound)
        return 1 - min(max(t, 0), 1)
    }

    func scene(at hour: Double) -> Scene? {
        guard let first = scenes.first, let last = scenes.last else { return nil }
        guard let next = scenes.firstIndex(where: { $0.hour > hour }) else { return last }
        guard next > 0 else { return first }
        let a = scenes[next - 1], b = scenes[next], t = (hour - a.hour) / (b.hour - a.hour), k = t * t * (3 - 2 * t)
        return Scene(hour: hour, cloud: a.cloud + (b.cloud - a.cloud) * k, rain: a.rain + (b.rain - a.rain) * k, fog: a.fog + (b.fog - a.fog) * k)
    }
}
