import Foundation

/// The four things any screen can be. `loaded` carries the value, so a view cannot show content it does not have.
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

    var isEmpty: Bool {
        if case .empty = self { return true }
        return false
    }

    var failure: LoadFailure? {
        if case .failed(let failure) = self { return failure }
        return nil
    }

    /// A reload keeps showing what is already there. Only a first load or a retry shows the skeleton.
    var needsSkeleton: Bool { value == nil && !isEmpty }
}

extension LoadState: Equatable where Value: Equatable {}
extension LoadState: Sendable where Value: Sendable {}

/// What the view models need from the outside world. One value to inject, so tests can hold time still.
@MainActor
struct AppContext {
    let repository: any WorkoutRepository
    let screen: any ScreenAwake
    let alerts: any RestAlerts
    var calendar = Calendar.current
    var now: @MainActor () -> Date = { Date() }
}

/// Why the log would not open, which decides what can be done about it.
enum LoadFailure: Sendable {
    /// Something got in the way this time. Trying again may well work.
    case unavailable
    /// The file is damaged for good, so the way on is a new log.
    case damaged
    case fromNewerVersion

    init(_ error: any Error) {
        self = switch error as? RepositoryError {
        case .unreadable: .damaged
        case .fromNewerVersion: .fromNewerVersion
        case .unavailable, .stillReadable, .writeFailed, nil: .unavailable
        }
    }

    var message: String {
        switch self {
        case .unavailable: "The log file wouldn’t open. Nothing has been changed or deleted."
        case .damaged: "The file is damaged. Nothing in it has been changed or deleted, and it stays on this phone if you start a new log."
        case .fromNewerVersion: "A newer version of Klang saved it. Update the app to open it. Nothing has been changed or deleted."
        }
    }
}

enum FailureCopy {
    static let unsaved = "That didn’t save. Your last saved version is safe."
}
