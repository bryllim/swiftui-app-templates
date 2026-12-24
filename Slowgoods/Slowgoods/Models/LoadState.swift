import Foundation

/// The only four things a screen can be doing.
enum LoadState<Value: Sendable>: Sendable {
    case loading
    case empty
    case loaded(Value)
    case failed(ShopFault)

    var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }

    var fault: ShopFault? {
        if case .failed(let fault) = self { fault } else { nil }
    }

    var isLoading: Bool {
        if case .loading = self { true } else { false }
    }

    var isEmpty: Bool {
        if case .empty = self { true } else { false }
    }
}

extension LoadState: Equatable where Value: Equatable {}

enum ShopFault: Error, Sendable, Hashable {
    case offline
    /// The file on this phone could not be read or written.
    case storage
    /// These ran out between filling the bag and paying.
    case soldOut([String])
    case paymentDeclined
    case emptyBag

    /// Anything thrown becomes something the app knows how to explain.
    init(_ error: any Error) {
        self = error as? ShopFault ?? .storage
    }
}
