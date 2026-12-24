import Foundation

/// The four things a screen can be. Every screen draws all of them.
enum LoadState<Value: Sendable>: Sendable {
    case loading
    case empty
    case loaded(Value)
    case failed(LoadFailure)

    var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }

    var isLoading: Bool {
        if case .loading = self { true } else { false }
    }

    var failure: LoadFailure? {
        if case .failed(let failure) = self { failure } else { nil }
    }
}

extension LoadState: Equatable where Value: Equatable {}

/// Why a screen has nothing to show, in terms the person can act on.
enum LoadFailure: Error, Hashable, Sendable {
    /// Reading did not work this time. The file is untouched.
    case unavailable
    /// The file is there but makes no sense, so retrying alone may never help.
    case unreadable
}
