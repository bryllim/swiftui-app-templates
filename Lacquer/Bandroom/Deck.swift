import Foundation

/// What comes out of the needle: reads a recording at any speed, forwards or back, without ever clicking.
///
/// This is plain arithmetic with no engine attached, so it can be run and measured without a loudspeaker.
/// `Deck` is told what to do from the app and asked for sound from the audio thread, so nothing here
/// allocates, locks or waits.
public struct Needle: Sendable {
    /// Where on the recording it is, in frames. Fractional, because speeds are.
    public private(set) var place = 0.0
    /// 1 is 33 turns a minute.
    public private(set) var speed = 0.0
    /// How far the needle is down, 0 to 1.
    public private(set) var weight: Float = 0

    private var goal = 0.0
    private var goalWeight: Float = 0
    /// Somewhere to be put down once it has been lifted.
    private var jump: Double?

    /// Lifting or lowering takes this long, in seconds. Shorter clicks; longer feels slow.
    private let lift: Float = 0.022

    public init() {}

    public var isSilent: Bool { weight == 0 }
    /// Lifted, on its way to somewhere else.
    public var isJumping: Bool { jump != nil }

    /// Sets the speed to settle at. The platter has weight, so it takes a moment.
    public mutating func turn(at speed: Double) { goal = speed }

    public mutating func setDown(_ isDown: Bool) { goalWeight = isDown ? 1 : 0 }

    /// Lifts, moves and lowers again. If it is already up, it moves at once.
    public mutating func move(to frame: Double) {
        if weight == 0 { (place, jump) = (frame, nil) } else { jump = frame }
    }

    /// Fills `count` frames and says whether it reached the end of the recording.
    public mutating func play(_ samples: UnsafePointer<Int16>, frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, count: Int,
                              volume: Float, hand: Double? = nil) -> Bool {
        let step = 1 / (lift * Float(sampleRate)), scale = volume / 32_768
        // Under a hand the record follows closely; on its own it eases, as a motor does.
        let ease = hand == nil ? 0.0004 : 0.0022
        let wanted = hand ?? goal
        for index in 0..<count {
            speed += (wanted - speed) * ease
            if abs(wanted - speed) < 0.00001 { speed = wanted }
            let target: Float = jump == nil ? goalWeight : 0
            weight += min(max(target - weight, -step), step)
            if weight <= 0, let to = jump { (place, jump) = (to, nil) }
            guard weight > 0, frames > 3 else { (left[index], right[index]) = (0, 0); continue }

            let at = min(max(place, 0), Double(frames - 1)), whole = Int(at), t = Float(at - Double(whole))
            // A stationary record makes no sound, and a slow one little.
            let motion = Float(min(abs(speed) * 2.5, 1)), smooth = weight * weight * (3 - 2 * weight)
            let gain = scale * smooth * motion
            left[index] = Self.between(samples, whole, t, frames, 0) * gain
            right[index] = Self.between(samples, whole, t, frames, 1) * gain
            place += speed
            if place >= Double(frames - 1) {
                place = Double(frames - 1)
                for rest in index + 1..<max(count, index + 1) { (left[rest], right[rest]) = (0, 0) }
                return true
            }
            if place < 0 { place = 0 }
        }
        return false
    }

    /// A smooth curve through the four samples round a point.
    @inline(__always) private static func between(_ samples: UnsafePointer<Int16>, _ at: Int, _ t: Float, _ frames: Int, _ channel: Int) -> Float {
        let b = Float(samples[at * 2 + channel])
        guard t > 0 else { return b }
        let a = Float(samples[max(at - 1, 0) * 2 + channel])
        let c = Float(samples[min(at + 1, frames - 1) * 2 + channel]), d = Float(samples[min(at + 2, frames - 1) * 2 + channel])
        return b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)))
    }
}
