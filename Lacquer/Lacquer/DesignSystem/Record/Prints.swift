import CoreGraphics
import Foundation
import Pressroom
import SwiftUI

/// One of the pictures a record is made of, described. Equal requests are equal pictures.
enum PrintRequest: Sendable, Hashable {
    enum Layer: Sendable, Hashable { case resin, glow, gleam, standing, pool }

    case record(Pressing, Studio, Layer, radius: Int, warp: Int)
    case label(LabelContent, diameter: Int)
    case arm(Studio.Hour, scale: Int, isShadow: Bool)

    /// Made for the player, which shows a record much larger than the shelf does.
    fileprivate var isForDeck: Bool {
        if case .record(_, let studio, _, let radius, _) = self { return studio.view == .deck && radius > 300 }
        return false
    }

    fileprivate func develop() -> CGImage? {
        switch self {
        case .record(let pressing, let studio, let layer, let radius, let warp):
            let press = Press(pressing, studio: studio, radius: radius, warp: Float(warp) / 100)
            return switch layer {
            case .resin: press.resin()
            case .glow: press.glow()
            case .gleam: press.gleam()
            case .standing: press.standing()
            case .pool: press.pool(softness: studio.view == .deck ? 0.22 : 0.075)
            }
        case .label(let content, let diameter): return LabelArt.image(content, diameter: diameter)
        case .arm(let hour, let scale, let isShadow):
            let arm = Arm(scale: Double(scale), hour: hour)
            return isShadow ? arm.silhouette() : arm.image()
        }
    }
}

/// A finished picture. Whoever is showing it keeps it.
final class Print: Sendable {
    let image: CGImage
    init(_ image: CGImage) { self.image = image }
    var cost: Int { image.bytesPerRow * image.height }
}

/// Makes the pictures away from the main thread and remembers them. Moving a record only ever moves pictures.
///
/// What is on screen is kept by the views showing it. Beyond that, the size the shelf uses is kept for every record, because all of
/// them pass by in one swipe. A record at the player's size is three times as heavy, so only the last two or so of those are kept.
enum Prints {
    private final class Key: NSObject {
        let request: PrintRequest
        private let number: Int
        init(_ request: PrintRequest) { (self.request, number) = (request, request.hashValue) }
        override var hash: Int { number }
        override func isEqual(_ object: Any?) -> Bool { (object as? Key)?.request == request }
    }

    private struct Shown { weak var print: Print? }

    /// `NSCache` is safe from any thread but does not say so to the compiler. Everything else is behind the lock.
    private final class Drawer: @unchecked Sendable {
        let shelf = NSCache<Key, Print>(), deck = NSCache<Key, Print>()
        private let lock = NSLock()
        private var shown: [Key: Shown] = [:]

        init() { (shelf.totalCostLimit, deck.totalCostLimit) = (96 << 20, 48 << 20) }

        private func cache(for key: Key) -> NSCache<Key, Print> { key.request.isForDeck ? deck : shelf }

        func find(_ key: Key) -> Print? { cache(for: key).object(forKey: key) ?? lock.withLock { shown[key]?.print } }

        func keep(_ print: Print, _ key: Key) {
            cache(for: key).setObject(print, forKey: key, cost: print.cost)
            lock.withLock {
                shown = shown.filter { $0.value.print != nil }
                shown[key] = Shown(print: print)
            }
        }

        var weight: Int { lock.withLock { shown.values.reduce(0) { $0 + ($1.print?.cost ?? 0) } } }
    }

    private static let drawer = Drawer()

    /// The picture, if it is ready.
    static func finished(_ request: PrintRequest) -> Print? { drawer.find(Key(request)) }

    @discardableResult
    static func develop(_ request: PrintRequest, priority: TaskPriority = .userInitiated) async -> Print? {
        if let done = finished(request) { return done }
        return await Task.detached(priority: priority) {
            guard let image = request.develop() else { return nil }
            let print = Print(image)
            drawer.keep(print, Key(request))
            return print
        }.value
    }

    /// Lets go of everything that is not being shown.
    static func tidy() {
        drawer.shelf.removeAllObjects()
        drawer.deck.removeAllObjects()
    }

    /// How many bytes of pictures there are, shown or kept.
    static var weight: Int { drawer.weight }
}

/// Shows a print, drawn to fill the frame it is given.
struct PrintView: View {
    var request: PrintRequest
    @Environment(\.printPriority) private var priority

    /// Held on to while it is on screen, so nothing can take it away. Until the next one is ready the last one stays.
    @State private var shown: (request: PrintRequest, print: Print)?

    private var print: Print? { shown?.request == request ? shown?.print : Prints.finished(request) ?? shown?.print }

    var body: some View {
        ZStack {
            if let image = print?.image { Image(decorative: image, scale: 1).resizable().interpolation(.high) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: request) {
            guard shown?.request != request, let print = await Prints.develop(request, priority: priority), !Task.isCancelled else { return }
            shown = (request, print)
        }
        .accessibilityHidden(true)
    }
}

private struct PrintPriorityKey: EnvironmentKey { static let defaultValue = TaskPriority.userInitiated }

extension EnvironmentValues {
    /// How soon pictures are needed. What is barely in view can wait for what is in the middle.
    var printPriority: TaskPriority {
        get { self[PrintPriorityKey.self] }
        set { self[PrintPriorityKey.self] = newValue }
    }
}

extension Pressing {
    /// A colour and one side's grooves, ready for the press.
    init(_ colour: Colourway, plan: SidePlan = SidePlan([]), loudness: [Track.ID: [Double]] = [:]) {
        let pattern: Pattern = switch colour.pattern {
        case .plain: .plain
        case .marbled: .marbled
        case .halves: .halves
        }
        let bands = plan.bands.map { Cut.Band(outer: Float($0.outer), inner: Float($0.inner), loudness: (loudness[$0.track] ?? []).map(Float.init)) }
        self.init(tint: Colour(colour.tint), second: colour.second.map { Colour($0) }, pattern: pattern, body: Float(colour.body),
                  seed: UInt32(truncatingIfNeeded: colour.seed), cut: bands.isEmpty ? Cut() : Cut(bands: bands))
    }

    init(_ colour: Colourway, side: Side, of album: Album) {
        let tracks = album.tracks(on: side)
        self.init(colour, plan: SidePlan(tracks), loudness: Dictionary(tracks.map { ($0.id, $0.loudness) }) { first, _ in first })
    }
}

private extension Colour {
    init(_ tint: Colourway.Tint) { self.init(Float(tint.red), Float(tint.green), Float(tint.blue)) }
}
