import Foundation

/// The four conditions a screen can be in.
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

/// What went wrong and whether anything was lost, in plain words.
struct LoadFailure: Error, Hashable, Sendable {
    var title: String
    var message: String
    /// Trying again will never help, so there is a second way on: beginning with no places.
    var canStartOver = false

    init(_ error: any Error) {
        if let error = error as? RepositoryError {
            title = "Your places would not open"
            canStartOver = error == .unreadable
            message = switch error {
            case .fromNewerVersion: "They were saved by a newer version of Cirrus. Update the app to open them. Nothing has been changed."
            case .unreadable: "The file they are saved in is damaged. Nothing in it has been changed or deleted."
            default: "Nothing has been changed or deleted. Try again in a moment."
            }
        } else if error is CityError {
            title = "The list of cities would not open"
            message = "Your places are safe. Try again in a moment."
        } else {
            title = "The weather did not arrive"
            message = "Your places are safe. Check your connection and try again."
        }
    }
}
