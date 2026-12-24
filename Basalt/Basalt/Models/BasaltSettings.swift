import Foundation

enum AppearanceChoice: String, Codable, CaseIterable, Sendable {
    case system, light, dark
}

/// How the end of a session is made known while the app is open.
enum Ending: String, Codable, CaseIterable, Sendable {
    case sound, haptic, both, quiet

    var hasSound: Bool { self == .sound || self == .both }
    var hasHaptic: Bool { self == .haptic || self == .both }
}

struct BasaltSettings: Codable, Hashable, Sendable {
    /// Minutes the dial starts at.
    var focusMinutes = 25
    var restMinutes = 5
    var longRestMinutes = 15
    /// Every how many full sessions the break is a long one. Zero is never.
    var longRestEvery = 4
    /// Minutes a day, over every project. Zero is no aim.
    var dailyAim = 180
    var appearance = AppearanceChoice.system
    var ending = Ending.both
    /// Whether a notification is sent when a session ends with the app closed. Only ever turned on by the
    /// person, because turning it on is what asks for permission.
    var notifies = false

    /// What each number can be, and in what steps.
    static let focusChoices = Array(stride(from: 5, through: MinuteDial.range.upperBound, by: 5))
    static let restChoices = [3, 5, 7, 10, 15]
    static let longRestChoices = [10, 15, 20, 25, 30, 45]
    static let longRestEveryChoices = [0, 2, 3, 4, 5, 6]
    static let dailyAimChoices = Array(stride(from: 0, through: 480, by: 30))
}

extension BasaltSettings {
    /// Every value has a default, so a garden saved before a setting existed still opens.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        focusMinutes = MinuteDial.clamped(try container.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? focusMinutes)
        restMinutes = max(try container.decodeIfPresent(Int.self, forKey: .restMinutes) ?? restMinutes, 1)
        longRestMinutes = max(try container.decodeIfPresent(Int.self, forKey: .longRestMinutes) ?? longRestMinutes, 1)
        longRestEvery = max(try container.decodeIfPresent(Int.self, forKey: .longRestEvery) ?? longRestEvery, 0)
        dailyAim = max(try container.decodeIfPresent(Int.self, forKey: .dailyAim) ?? dailyAim, 0)
        appearance = (try? container.decode(AppearanceChoice.self, forKey: .appearance)) ?? appearance
        ending = (try? container.decode(Ending.self, forKey: .ending)) ?? ending
        notifies = try container.decodeIfPresent(Bool.self, forKey: .notifies) ?? notifies
    }
}
