import Foundation

/// The four things a screen can be. One value, so impossible combinations can't be represented.
enum LoadState<Value: Sendable>: Sendable {
    case loading
    case empty
    case loaded(Value)
    case failed(JournalFailure)

    var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }

    var isLoading: Bool {
        if case .loading = self { true } else { false }
    }

    var failure: JournalFailure? {
        if case .failed(let failure) = self { failure } else { nil }
    }
}

extension LoadState: Equatable where Value: Equatable {}

extension JournalFailure {
    /// Anything a repository throws that isn't ours still has to be shown as something.
    init(_ error: any Error) { self = error as? JournalFailure ?? .unavailable }
}
