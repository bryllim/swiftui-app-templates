import Foundation
import Observation

/// The last thing that can be taken back. There is one for the whole app, because there is one place on screen that offers it.
@MainActor
@Observable
final class UndoViewModel {
    struct Offer: Identifiable {
        let id = UUID()
        var text: String
        fileprivate var revert: () -> Void
    }

    private(set) var offer: Offer?
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private let patience: Duration

    init(patience: Duration = .seconds(7)) { self.patience = patience }

    func offer(_ text: String, revert: @escaping () -> Void) {
        let new = Offer(text: text, revert: revert)
        offer = new
        timer?.cancel()
        timer = Task { [patience] in
            try? await Task.sleep(for: patience)
            if !Task.isCancelled, offer?.id == new.id { offer = nil }
        }
    }

    func undo() {
        timer?.cancel()
        offer?.revert()
        offer = nil
    }
}
