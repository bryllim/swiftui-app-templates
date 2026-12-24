import Foundation
import Observation

/// A brief message at the foot of the screen: something failed, or something was done that can be undone.
struct Notice: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable { case failed, done }

    let id = UUID()
    var text: String
    var kind = Kind.failed
    var canUndo = false
}

/// The last thing said about a change, and the way back from it.
///
/// There is one for the whole app, on the desk. A sheet that deletes something and then closes leaves its
/// notice behind, still with a way back.
@MainActor
@Observable
final class NoticeBoard {
    private(set) var notice: Notice?
    @ObservationIgnored private var reversal: (() async throws -> Void)?

    func say(_ text: String, undo: (() async throws -> Void)?) {
        reversal = undo
        notice = Notice(text: text, kind: .done, canUndo: undo != nil)
    }

    /// Says why something could not be done.
    func report(_ error: any Error) {
        reversal = nil
        notice = Notice(text: LoadFailure(error).message)
    }

    func dismiss() { (notice, reversal) = (nil, nil) }

    /// Puts things back. If that cannot be saved the way back stays open, because it may be the only one.
    func undo() async {
        guard let reversal else { return }
        dismiss()
        do { try await reversal() } catch {
            self.reversal = reversal
            notice = Notice(text: LoadFailure(error).message, canUndo: true)
        }
    }
}

/// A screen or sheet that changes things. What it has to say goes on the desk's board.
@MainActor
protocol EditingModel: ScreenModel {}

extension EditingModel {
    /// Makes a change and says so, or says why it could not be made.
    /// - Parameters:
    ///   - text: What to say once it is done. Changes that show for themselves say nothing, and leave what was said before.
    ///   - undo: Puts things back.
    @discardableResult
    func perform(saying text: String? = nil, undo: (() async throws -> Void)? = nil, _ change: () async throws -> Void) async -> Bool {
        do {
            try await change()
            if let text { desk.board.say(text, undo: undo) } else if desk.board.notice?.kind == .failed { desk.board.dismiss() }
            return true
        } catch {
            desk.board.report(error)
            return false
        }
    }
}
