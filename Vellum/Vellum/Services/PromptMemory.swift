import Foundation

/// Remembers how many times today's question has been swapped, so it survives a relaunch.
protocol PromptMemory: Sendable {
    func swaps(on day: LocalDay) -> Int
    func remember(swaps: Int, on day: LocalDay)
}

struct StoredPromptMemory: PromptMemory {
    private static let dayKey = "prompt.day"
    private static let swapsKey = "prompt.swaps"

    func swaps(on day: LocalDay) -> Int {
        let defaults = UserDefaults.standard
        return defaults.integer(forKey: Self.dayKey) == day.ordinal ? defaults.integer(forKey: Self.swapsKey) : 0
    }

    func remember(swaps: Int, on day: LocalDay) {
        UserDefaults.standard.set(day.ordinal, forKey: Self.dayKey)
        UserDefaults.standard.set(swaps, forKey: Self.swapsKey)
    }
}

/// Starts from the day's own card every time.
struct ForgetfulPromptMemory: PromptMemory {
    func swaps(on day: LocalDay) -> Int { 0 }
    func remember(swaps: Int, on day: LocalDay) {}
}
