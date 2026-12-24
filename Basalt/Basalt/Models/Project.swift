import Foundation

/// Something a person gives their attention to.
struct Project: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var name: String
    /// Minutes a day the person means to give it. Zero is no aim.
    var dailyAim: Int
    var stone: Pebble
    /// Out of the way, with every session it ever had still in the garden.
    var isArchived: Bool

    init(id: UUID = UUID(), name: String, dailyAim: Int = 0, stone: Pebble, isArchived: Bool = false) {
        self.id = id
        self.name = name
        self.dailyAim = dailyAim
        self.stone = stone
        self.isArchived = isArchived
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        dailyAim = try container.decode(Int.self, forKey: .dailyAim)
        // A stone from a newer Basalt is no reason to lose the project.
        stone = (try? container.decode(Pebble.self, forKey: .stone)) ?? .egg
        isArchived = try container.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
    }
}

/// The stones there are to choose from. Each project has one, and keeps it.
enum Pebble: String, Codable, CaseIterable, Sendable {
    case egg, river, loaf, round, wedge, long
}
