import Foundation
@testable import Vellum

let manila = TimeZone(identifier: "Asia/Manila") ?? .gmt
let lisbon = TimeZone(identifier: "Europe/Lisbon") ?? .gmt
let newYork = TimeZone(identifier: "America/New_York") ?? .gmt

func moment(_ iso: String) -> Date {
    ISO8601DateFormatter().date(from: iso)!
}

func entry(
    _ text: String = "A page", _ mood: Mood = .calm, tags: [String] = [],
    at iso: String = "2026-03-10T09:00:00Z", zone: TimeZone = .gmt, id: UUID = UUID()
) -> Entry {
    Entry(id: id, text: text, mood: mood, tags: tags, createdAt: moment(iso), timeZone: zone)
}

let noon = JournalClock.fixed(moment("2026-03-10T12:00:00Z"))

/// A folder that no other test shares.
func scratchFolder() -> URL {
    URL.temporaryDirectory.appending(path: "VellumTests-\(UUID().uuidString)", directoryHint: .isDirectory)
}

/// Waits for something that happens on another task, rather than sleeping and hoping.
@MainActor
func eventually(_ condition: () async -> Bool) async -> Bool {
    for _ in 0..<200 {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return false
}
