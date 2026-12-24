import Foundation

/// The four conditions every Lumen screen can be in.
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
    /// The journal is damaged for good, so the way on is a new one.
    var canStartOver: Bool

    init(title: String, message: String, canStartOver: Bool = false) {
        self.title = title
        self.message = message
        self.canStartOver = canStartOver
    }

    init(_ error: any Error) {
        switch error as? RepositoryError {
        case .habitMissing:
            self.init(title: "This habit is gone", message: "It was deleted, perhaps from another screen.")
        case .unwritable:
            self.init(title: "That didn't save", message: "Your phone wouldn't let Lumen write. What you had before is still here.")
        case .unreadable:
            self.init(title: "The journal would not open",
                      message: "The file is damaged. Nothing in it has been changed or deleted, and it stays on this phone if you start a new one.",
                      canStartOver: true)
        case .fromNewerVersion:
            self.init(title: "This journal needs a newer Lumen",
                      message: "It was saved by a later version. Update the app to open it. Nothing in it has been changed or deleted.")
        case .unavailable, .stillReadable, nil:
            self.init(title: "The journal would not open",
                      message: "Nothing in it has been changed or deleted.")
        }
    }
}
