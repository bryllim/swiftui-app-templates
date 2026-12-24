import CoreGraphics
import Foundation
import Gimbal

/// One picture of the instrument, described. Equal pictures are equal requests, so stills can be kept.
struct GyroStillRequest: Hashable, Sendable {
    var state: GyroState
    var finish: Finish
    /// The width of the largest ring, in points.
    var diameter: Double
    var scale: Double

    /// The side of the picture for a ring this wide. The rest is room for the shadow.
    static func side(for diameter: Double) -> Double { diameter / fit }
    static let fit = 0.76
}

/// Takes the pictures, off the main thread, and keeps the still ones.
enum GyroPress {
    /// A queue of its own: drawing fills several cores for a few milliseconds, which would hold up the shared pool.
    private static let queue = DispatchQueue(label: "com.bryllim.templates.meridian.gyro", qos: .userInteractive)

    struct Print: Sendable {
        var image: CGImage
        /// How long it took, for choosing the size of the next.
        var seconds: Double
    }

    static func take(_ instrument: Instrument, _ pose: Pose, _ shot: Shot) async -> Print? {
        await withCheckedContinuation { waiting in
            queue.async {
                let start = DispatchTime.now().uptimeNanoseconds
                let image = Workshop.picture(of: instrument, in: pose, shot)
                let seconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
                waiting.resume(returning: image.map { Print(image: $0, seconds: seconds) })
            }
        }
    }

    // MARK: Stills

    private final class Key: NSObject {
        let request: GyroStillRequest
        init(_ request: GyroStillRequest) { self.request = request }
        override var hash: Int { request.hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? Key)?.request == request }
    }

    /// `NSCache` is safe from any thread but does not say so to the compiler.
    private struct Shelf: @unchecked Sendable {
        let cache = NSCache<Key, CGImage>()
        init() { cache.totalCostLimit = 48 << 20 }
    }

    private static let shelf = Shelf()

    static func kept(_ request: GyroStillRequest) -> CGImage? { shelf.cache.object(forKey: Key(request)) }

    static func still(_ request: GyroStillRequest) async -> CGImage? {
        if let done = kept(request) { return done }
        var attitude = GyroAttitude(request.state)
        let size = GyroDesign.OpticalSize(points: request.diameter)
        // As small as an icon, the dim moods would be lost against black.
        if size == .mark, request.finish == .graphite { attitude.light = max(attitude.light * 1.5, 0.95) }
        let instrument = GyroDesign.instrument(request.state, finish: request.finish, size: size, glow: Double(attitude.glow))
        let side = Int((GyroStillRequest.side(for: request.diameter) * request.scale).rounded())
        guard let print = await take(instrument, attitude.pose(), Shot(side: side, fit: Float(GyroStillRequest.fit), looks: 12)) else { return nil }
        shelf.cache.setObject(print.image, forKey: Key(request), cost: print.image.bytesPerRow * print.image.height)
        return print.image
    }
}
