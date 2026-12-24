/// Every screen is always in exactly one of these.
enum LoadState<Value> {
    case loading
    case empty
    case loaded(Value)
    case failed(LoadFailure)

    var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }

    var isLoading: Bool { if case .loading = self { true } else { false } }
    var isEmpty: Bool { if case .empty = self { true } else { false } }
    var failure: LoadFailure? { if case .failed(let failure) = self { failure } else { nil } }
    var isFailed: Bool { failure != nil }
}

/// Why nothing could be shown, as far as it changes what can be done about it.
enum LoadFailure: Sendable, Hashable {
    /// It may work the next time.
    case passing
    /// It will never work: the file makes no sense.
    case damaged
    case newer

    init(_ error: any Error) {
        self = switch error as? LibraryFault {
        case .damaged: .damaged
        case .fromNewerVersion: .newer
        default: .passing
        }
    }

    /// Said instead of a screen's own words when there is more to say than to try again.
    var message: String? {
        switch self {
        case .passing: nil
        case .damaged: "The file that keeps your mixes, your listening and your place is damaged. It has not been deleted."
        case .newer: "It was saved by a newer version of Lacquer. Nothing has been lost. Update the app to open it."
        }
    }
}

extension LoadState: Sendable where Value: Sendable {}
extension LoadState: Equatable where Value: Equatable {}
