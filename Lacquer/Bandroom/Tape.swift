import Foundation

/// The rate everything is played and stored at.
public let sampleRate = 44_100.0

/// Where the players are recorded: two channels, and a third that feeds the room.
final class Tape {
    let count: Int
    let left: UnsafeMutablePointer<Float>
    let right: UnsafeMutablePointer<Float>
    let send: UnsafeMutablePointer<Float>

    init(seconds: Double) {
        count = Int(seconds * sampleRate)
        left = .allocate(capacity: count)
        right = .allocate(capacity: count)
        send = .allocate(capacity: count)
        for channel in [left, right, send] { channel.initialize(repeating: 0, count: count) }
    }

    deinit {
        for channel in [left, right, send] { channel.deallocate() }
    }
}

/// Where a voice sits: how loud, how far to one side, and how much of it the room hears.
struct Seat {
    var gain: Float
    /// -1 is hard left, 1 hard right.
    var pan: Float = 0
    var send: Float

    /// Equal power, so a voice is as loud at the side as in the middle.
    var left: Float { gain * cos((pan + 1) * .pi / 4) }
    var right: Float { gain * sin((pan + 1) * .pi / 4) }
}

/// One turn of a sine, looked up. Three times as quick as asking for it.
enum Wave {
    static let size = 4096
    static let sine: [Float] = (0...size).map { Float(sin(Double($0) / Double(size) * 2 * .pi)) }

    /// `phase` counts turns, and may be negative.
    @inline(__always) static func read(_ table: UnsafePointer<Float>, _ phase: Float) -> Float {
        let place = (phase - phase.rounded(.down)) * Float(size), low = min(Int(place), size - 1)
        return table[low] + (table[low + 1] - table[low]) * (place - Float(low))
    }
}

@inline(__always) func hertz(_ pitch: Int) -> Double { 440 * pow(2, Double(pitch - 69) / 12) }

/// How much is left of something after each sample, if it falls to about a third in `seconds`.
@inline(__always) func fade(_ seconds: Double) -> Float { Float(exp(-1 / (max(seconds, 0.0005) * sampleRate))) }

/// White noise with a memory of its own.
struct Hiss {
    private var state: UInt32
    init(_ seed: UInt64) { state = UInt32(truncatingIfNeeded: seed &* 2_654_435_761) | 1 }

    /// -1 to 1.
    @inline(__always) mutating func next() -> Float {
        state ^= state << 13
        state ^= state >> 17
        state ^= state << 5
        return Float(Int32(bitPattern: state)) * (1 / 2_147_483_648)
    }
}

/// A two-pole filter, after Andrew Simper's state-variable design, which stays steady when it is moved.
struct Filter {
    private var one: Float = 0, two: Float = 0
    private let a1: Float, a2: Float, a3: Float, k: Float

    init(_ frequency: Double, q: Double = 0.707) {
        let g = tan(.pi * min(frequency, sampleRate * 0.45) / sampleRate)
        k = Float(1 / q)
        a1 = Float(1 / (1 + g * (g + 1 / q)))
        a2 = Float(g) * a1
        a3 = Float(g) * a2
    }

    @inline(__always) mutating func run(_ x: Float) -> (low: Float, band: Float, high: Float) {
        let v3 = x - two
        let v1 = a1 * one + a2 * v3, v2 = two + a2 * one + a3 * v3
        one = 2 * v1 - one
        two = 2 * v2 - two
        return (v2, v1, x - k * v1 - v2)
    }
}
