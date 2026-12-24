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

extension LoadState {
    /// Which of the four it is, whatever it holds. Lets a screen animate between states and not within one.
    enum Kind: Hashable, Sendable { case loading, empty, loaded, failed }

    var kind: Kind {
        switch self {
        case .loading: .loading
        case .empty: .empty
        case .loaded: .loaded
        case .failed: .failed
        }
    }
}

extension LoadState {
    /// Leaving a screen while it loads cancels the reading. That is not something to report when it is opened again.
    mutating func fail(_ error: any Error) {
        guard !(error is CancellationError) else { return }
        self = .failed(LoadFailure(error))
    }
}

extension LoadState: Equatable where Value: Equatable {}
extension LoadState: Sendable where Value: Sendable {}

/// What went wrong, in words a person can use.
struct LoadFailure: Error, Hashable, Sendable {
    var title: String
    var message: String
    /// False when the thing itself is gone, because trying again would find the same.
    var canRetry: Bool
    /// Only for a damaged library, which no amount of trying will open.
    var canStartOver: Bool

    init(title: String, message: String, canRetry: Bool = true, canStartOver: Bool = false) {
        (self.title, self.message, self.canRetry, self.canStartOver) = (title, message, canRetry, canStartOver)
    }

    init(_ error: any Error) {
        switch error as? RepositoryError {
        case .deckMissing:
            self.init(title: "This deck is gone", message: "It was deleted, perhaps from another screen.", canRetry: false)
        case .cardMissing:
            self.init(title: "This card is gone", message: "It was deleted, perhaps from another screen.", canRetry: false)
        case .unwritable:
            self.init(title: "That didn’t save", message: "Your phone wouldn’t let Facet write. What you had before is still here.")
        case .unreadable:
            self.init(title: "Your decks can’t be read", message: "The file they are kept in is damaged. It has been left as it is.", canStartOver: true)
        case .fromNewerVersion:
            self.init(title: "Facet needs an update", message: "Your decks were saved by a newer version. Update the app to open them.", canRetry: false)
        case .unavailable, .stillReadable, nil:
            self.init(title: "Your decks wouldn’t open", message: "Nothing in them has been changed or lost.")
        }
    }
}
