import CoreGraphics
import Foundation
import Lapidary

/// Where stones are photographed, away from the main thread.
///
/// A still has many rays to a pixel, is made once when the stone comes to rest, and is kept. A draft has one, and is
/// made on the processor for every frame of a moving stone, but only where Metal cannot draw it.
enum Darkroom {
    struct Draft: @unchecked Sendable {
        /// Pictures are immutable once made, so handing them between threads is safe.
        var stone: CGImage?
        var cast: CGImage?
        var milliseconds: Double
    }

    struct Still: @unchecked Sendable {
        var stone: CGImage?
        var cast: CGImage?
    }

    private static let drafts = DispatchQueue(label: "facet.drafts", qos: .userInteractive)
    private static let stills = DispatchQueue(label: "facet.stills", qos: .userInitiated)

    static func draft(_ shot: Shot, side: Int, ground: Float?) async -> Draft {
        await withCheckedContinuation { continuation in
            drafts.async {
                let start = DispatchTime.now().uptimeNanoseconds
                let stone = shot.image(side: side, samples: 1)
                let cast = ground.flatMap { shot.cast(side: 200, rays: 60_000, ground: $0) }
                let spent = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
                continuation.resume(returning: Draft(stone: stone, cast: cast, milliseconds: spent))
            }
        }
    }

    /// The finished picture. Small stones get more samples, since every pixel of them holds more of the stone.
    static func still(_ shot: Shot, side: Int, ground: Float?) async -> Still {
        if let print = await MetalTracer.ready?.picture(shot, side: side, samples: side < 200 ? 32 : 16, ground: ground) {
            return Still(stone: print.stone, cast: print.cast)
        }
        return await withCheckedContinuation { continuation in
            stills.async {
                continuation.resume(returning: Still(stone: shot.image(side: side, samples: side < 200 ? 24 : 10),
                                                     cast: ground.flatMap { shot.cast(side: 420, rays: 260_000, ground: $0) }))
            }
        }
    }
}

/// Stills already made. The system empties it when memory runs short; they can always be made again.
@MainActor
enum StillCache {
    private final class Entry {
        let still: Darkroom.Still
        init(_ still: Darkroom.Still) { self.still = still }
    }

    private static let entries: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.totalCostLimit = 64 * 1_024 * 1_024
        return cache
    }()

    static subscript(key: String) -> Darkroom.Still? {
        get { entries.object(forKey: key as NSString)?.still }
        set {
            guard let newValue else { return entries.removeObject(forKey: key as NSString) }
            let cost = [newValue.stone, newValue.cast].compactMap(\.self).reduce(0) { $0 + $1.bytesPerRow * $1.height }
            entries.setObject(Entry(newValue), forKey: key as NSString, cost: cost)
        }
    }
}
