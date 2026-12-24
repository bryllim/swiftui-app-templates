import Foundation
import Observation

/// The four conditions every screen can be in.
enum LoadState<Value> {
    case loading
    case empty
    case loaded(Value)
    case failed(LoadFailure)

    var value: Value? {
        if case .loaded(let value) = self { return value }
        return nil
    }

    var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }
}

extension LoadState: Equatable where Value: Equatable {}
extension LoadState: Sendable where Value: Sendable {}

/// What went wrong, in words a person can use.
struct LoadFailure: Error, Hashable, Sendable {
    var title: String
    var message: String
    /// Trying again will never help, so there has to be another way on.
    var canStartOver = false

    init(title: String, message: String, canStartOver: Bool = false) { (self.title, self.message, self.canStartOver) = (title, message, canStartOver) }

    init(_ error: any Error) {
        switch error as? RepositoryError {
        case .tripMissing: self.init(title: "This is gone", message: "It was deleted, perhaps from another screen. Nothing else has changed.")
        case .unwritable: self.init(title: "That didn’t save", message: "Your phone would not let Meridian write. What you had before is still here.")
        case .unreadable: self.init(title: "Your trips would not open", message: "The file they are in cannot be read. Nothing in it has been changed or deleted.", canStartOver: true)
        case .readable: self.init(title: "Your trips opened after all", message: "They can be read again, so nothing was moved.")
        case .unavailable, nil: self.init(title: "Your trips would not open", message: "Nothing in them has been changed or deleted.")
        }
    }
}

/// What every view model needs: where trips are kept, what time it is, which trip is open, and where to say what was done.
@MainActor
@Observable
final class Desk {
    let repository: any TripRepository
    let time: any TimeSource
    let board = NoticeBoard()
    /// The trip opened from the list. Until one is, the dates decide.
    var chosen: Trip.ID?

    init(repository: any TripRepository, time: any TimeSource) { (self.repository, self.time) = (repository, time) }

    func trip(in logbook: Logbook) -> Trip? { chosen.flatMap(logbook.trip) ?? logbook.current(at: time.now) }

    /// Today's date, by the one rule every screen shares.
    func today(in logbook: Logbook) -> Day { logbook.today(at: time.now, phone: time.zone) }
}

/// Shared by every view model that shows part of the logbook.
@MainActor
protocol ScreenModel: AnyObject {
    associatedtype Content
    var desk: Desk { get }
    var state: LoadState<Content> { get set }
    /// What to show, or nothing if there is nothing. Throws when what it was about is gone.
    func content(from logbook: Logbook) throws -> Content?
}

extension ScreenModel {
    func load() async {
        do {
            let logbook = try await desk.repository.logbook()
            state = try content(from: logbook).map(LoadState.loaded) ?? .empty
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    /// For forms, which must not lose what has been typed when something else changes.
    func loadOnce() async {
        if state.value == nil { await load() }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// Reads once, then again whenever anything changes, for as long as the screen lives.
    func observe() async {
        // Listening first means a change made during the first read is not missed.
        let changes = await desk.repository.changes()
        await load()
        for await _ in changes { await load() }
    }
}
