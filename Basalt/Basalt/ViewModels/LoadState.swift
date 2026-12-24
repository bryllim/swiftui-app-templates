import Foundation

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
}

extension LoadState: Equatable where Value: Equatable {}
extension LoadState: Sendable where Value: Sendable {}

/// What went wrong, in words a person can use.
struct LoadFailure: Error, Hashable, Sendable {
    var title: String
    var message: String

    /// The garden is damaged for good, so the way on is a new one.
    var canStartOver = false

    init(_ error: any Error) {
        switch error as? RepositoryError {
        case .unwritable:
            title = "That didn't save"
            message = "Your phone wouldn't let Basalt write. What you had before is still here."
        case .unreadable:
            title = "The garden would not open"
            message = "The file is damaged. Nothing in it has been changed or deleted."
            canStartOver = true
        case .fromNewerVersion:
            title = "This garden needs a newer Basalt"
            message = "A later version saved it. Update the app to open it. Nothing in it has been changed or deleted."
        case .unavailable, .stillReadable, nil:
            title = "The garden would not open"
            message = "Nothing in it has been changed or deleted."
        }
    }
}
