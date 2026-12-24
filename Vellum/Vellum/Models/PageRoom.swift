import Foundation

/// How much room is left on this page.
///
/// Counts graphemes, the thing a person would call one letter: a flag, a family emoji or an "é"
/// typed as two code points each cost exactly one. Running over is allowed while writing (cutting
/// off a paste would destroy words) but an overfull page can't be kept until it is trimmed.
struct PageRoom: Equatable, Sendable {
    static let capacity = 280

    let used: Int

    init(used: Int) { self.used = used }
    init(text: String) { used = text.count }

    var remaining: Int { Self.capacity - used }
    var isOverfull: Bool { remaining < 0 }

    /// Nil until it matters. Nobody writes better for watching a counter.
    var notice: String? {
        switch remaining {
        case ..<0: "\(-remaining) over"
        case 0...60: "\(remaining) left"
        default: nil
        }
    }
}
