import Foundation

/// What a brand new library has in it, so that the first launch shows every screen in use. Dates are counted back from today.
///
/// To start empty instead, pass `Library()` to `FileLibraryRepository.standard` in AppEnvironment.swift.
enum SampleLibrary {
    static func make(now: Date = Date()) -> Library {
        func daysAgo(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }
        var library = Library(facing: Catalogue.lamplit.id)
        library.mixes = [
            Mix(id: fixed(1), title: "Late shift", tracks: ["lamplit/3", "night-ferry/2", "low-water/1", "lamplit/5", "night-ferry/4", "small-fires/4"], made: daysAgo(6)),
            Mix(id: fixed(2), title: "Washing up", tracks: ["long-field/2", "weather-inside/3", "small-fires/1", "long-field/5"], made: daysAgo(19)),
            Mix(id: fixed(3), title: "Rain on the train", tracks: ["two-rivers/2", "winter-kitchen/1", "weather-inside/1", "two-rivers/5", "low-water/4"], made: daysAgo(41))
        ]
        library.plays = plays(before: now)
        return library
    }

    /// Favourites come up more often than the rest, and there are days when nothing is played.
    private static func plays(before now: Date) -> [Play] {
        let habits: [(album: Album, evenings: [Double])] = [
            (Catalogue.lamplit, [1, 3, 4, 8, 11, 15, 16, 22, 27]), (Catalogue.lowWater, [2, 5, 9, 14, 20, 26]), (Catalogue.smallFires, [1, 7, 13, 21, 28]),
            (Catalogue.nightFerry, [4, 12, 19, 25]), (Catalogue.longField, [6, 17, 24]), (Catalogue.twoRivers, [10, 23]), (Catalogue.weatherInside, [18]),
            (Catalogue.winterKitchen, [9, 33, 40])
        ]
        var plays: [Play] = [], number = 100
        for (album, evenings) in habits {
            for days in evenings {
                var began = now.addingTimeInterval(-days * 86_400 - 2400)
                for track in album.tracks.prefix(Int(days) % 3 == 0 ? 3 : album.tracks.count) {
                    plays.append(Play(id: fixed(number), track: track.id, began: began, seconds: track.seconds))
                    began += track.seconds
                    number += 1
                }
            }
        }
        return plays.sorted { $0.began < $1.began }
    }

    private static func fixed(_ number: Int) -> UUID {
        let n = UInt16(truncatingIfNeeded: number)
        return UUID(uuid: (0x1A, 0xC9, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, UInt8(n >> 8), UInt8(n & 0xFF)))
    }
}
