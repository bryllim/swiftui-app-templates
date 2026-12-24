import SwiftUI

/// Where the app opens. In release builds this is always the default.
struct LaunchOptions {
    var place: Place = .pages
    var overlay: Overlay?
    var tray: ComposeTray?
    var isMonth = false
    var appearance: ColorScheme?
}

#if DEBUG
extension LaunchOptions {
    /// Reads `-screen`, `-state`, `-appearance` and `-tray`, so any state of any screen can be reached
    /// without touching the app:
    ///
    ///     simctl launch <device> com.bryllim.templates.vellum -screen patterns -state empty -appearance dark
    ///
    /// Screens are `pages`, `month`, `patterns`, `compose`, `reader` and `search`.
    /// `-state error` recovers four seconds after launch, so Try again can be seen to work.
    /// `-state` swaps the real journal for one in memory. Without it the app runs on its own data.
    static func read(_ defaults: UserDefaults = .standard) -> (options: LaunchOptions, journal: Journal?) {
        var options = LaunchOptions()
        options.appearance = switch defaults.string(forKey: "appearance") {
        case "dark": .dark
        case "light": .light
        default: nil
        }
        options.tray = defaults.string(forKey: "tray").flatMap(ComposeTray.init(rawValue:))

        let state = defaults.string(forKey: "state")
        switch defaults.string(forKey: "screen") {
        case "month": options.isMonth = true
        case "patterns": options.place = .patterns
        case "compose": options.overlay = .compose(.newPage, prompt: PromptDeck.standard[0])
        case "reader": options.overlay = .reader(readerScope(isEmpty: state == "empty"))
        case "search": options.overlay = .search
        default: break
        }
        return (options, state.flatMap { journal(for: $0, isComposing: defaults.string(forKey: "screen") == "compose") })
    }

    private static func readerScope(isEmpty: Bool) -> ReaderScope {
        guard !isEmpty, let entry = PreviewJournal.entries.first(where: { $0.mood == .tender }) else { return .entry(UUID()) }
        return .entry(entry.id)
    }

    private static func journal(for state: String, isComposing: Bool) -> Journal? {
        switch state {
        case "loading": .sample(PreviewJournal.repository(.stalled))
        case "empty": .sample(PreviewJournal.empty())
        case "error": .sample(PreviewJournal.repository(.failingReadsUntil(Date().addingTimeInterval(4))))
        case "populated":
            .sample(isComposing
                ? MockJournalRepository(PreviewJournal.entries, drafts: [.newPage: PreviewJournal.draft])
                : PreviewJournal.repository())
        default: nil
        }
    }
}
#endif
