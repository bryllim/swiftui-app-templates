import Foundation

/// A finished recording: two channels of 16-bit samples, side by side.
public struct Recording: Sendable, Equatable {
    /// Left, right, left, right.
    public var samples: [Int16]
    public var frames: Int { samples.count / 2 }
    public var seconds: Double { Double(frames) / sampleRate }

    public init(samples: [Int16]) { self.samples = samples }

    /// How loud it is along its length, 0 to 1, for drawing.
    public func envelope(points: Int) -> [Float] {
        guard frames > 0, points > 0 else { return [] }
        var levels = (0..<points).map { point -> Float in
            let from = frames * point / points, to = max(frames * (point + 1) / points, from + 1)
            var sum: Float = 0, count: Float = 0
            for frame in stride(from: from, to: min(to, frames), by: 7) {
                let x = Float(samples[frame * 2]) / 32_768
                sum += x * x
                count += 1
            }
            return (sum / max(count, 1)).squareRoot()
        }
        // Measured against a loud passage and not against the single loudest moment, or one struck chord would flatten everything else.
        let loud = max(levels.sorted()[Int(Double(points - 1) * 0.97)], 0.0001)
        for index in levels.indices { levels[index] = min(levels[index] / loud, 1) }
        return levels
    }
}

public enum Mixdown {
    /// How loud every piece is brought to, in LUFS. Quiet for a record, so nothing needs squeezing to get there.
    public static let target = -18.0
    /// Nothing is ever louder than this, in decibels below full scale.
    public static let ceiling = -1.5

    /// Plays a score from beginning to end and mixes it. Gives nil if the task asking for it is cancelled.
    public static func record(_ score: Score) -> Recording? {
        guard let tape = play(score) else { return nil }
        Room().add(to: tape)
        return master(tape)
    }

    /// How loud one part is before the room and the level are applied, for checking the balance of a mix.
    static func loudness(of part: Note.Part, in score: Score) -> Double? {
        var alone = score
        alone.notes.removeAll { $0.part != part }
        return play(alone).map { Loudness.integrated($0.left, $0.right, count: $0.count) }
    }

    private static func play(_ score: Score) -> Tape? {
        let tape = Tape(seconds: score.length)
        let finished = Wave.sine.withUnsafeBufferPointer { sine -> Bool in
            guard let sine = sine.baseAddress else { return false }
            let players = Instruments(tape, sine: sine)
            for (number, note) in score.notes.enumerated() {
                if number % 64 == 0, Task.isCancelled { return false }
                players.play(note, seat: seat(note), number: number)
            }
            return true
        }
        return finished ? tape : nil
    }

    /// Where everybody sits. The tune is in the middle, the chords a little to one side, and only the drum and bass stay dry.
    private static func seat(_ note: Note) -> Seat {
        switch (note.part, note.voice) {
        case (.melody, .tines): Seat(gain: 0.34, pan: 0.06, send: 0.34)
        case (.melody, .felt): Seat(gain: 0.35, pan: 0.05, send: 0.36)
        case (.melody, .nylon): Seat(gain: 1.02, pan: 0.08, send: 0.34)
        case (.melody, .mallet): Seat(gain: 0.33, pan: 0.10, send: 0.42)
        case (.chords, .tines): Seat(gain: 0.145, pan: -0.24, send: 0.26)
        case (.chords, .felt): Seat(gain: 0.165, pan: -0.22, send: 0.30)
        case (.chords, .nylon): Seat(gain: 0.46, pan: -0.28, send: 0.28)
        case (.chords, _): Seat(gain: 0.14, pan: -0.24, send: 0.34)
        case (.pad, _): Seat(gain: 0.040, send: 0.40)
        case (.bass, _): Seat(gain: 0.26, send: 0.04)
        case (_, .brushSweep): Seat(gain: 0.66, pan: 0.20, send: 0.16)
        case (_, .brushTap): Seat(gain: 0.85, pan: 0.14, send: 0.20)
        case (_, .hat): Seat(gain: 0.33, pan: 0.30, send: 0.12)
        case (_, .thump): Seat(gain: 0.26, send: 0.05)
        default: Seat(gain: 0.2, send: 0.2)
        }
    }

    /// Clears out what is too low to hear, sets the level, and rounds off to 16 bits.
    private static func master(_ tape: Tape) -> Recording {
        let count = tape.count
        var (left, right) = (Filter(28), Filter(28))
        // And opens the very top a little, as cutting engineers do, because small speakers and soft players both lose it.
        var (airLeft, airRight) = (Filter(5200, q: 0.5), Filter(5200, q: 0.5))
        for index in 0..<count {
            let (l, r) = (left.run(tape.left[index]).high, right.run(tape.right[index]).high)
            tape.left[index] = l + airLeft.run(l).high * 0.45
            tape.right[index] = r + airRight.run(r).high * 0.45
        }
        let loudness = Loudness.integrated(tape.left, tape.right, count: count)
        let lift = Float(pow(10, (target - loudness) / 20)), top = Float(pow(10, ceiling / 20))
        // A soft shoulder for the odd peak: straight up to `knee`, then bending so that it can never pass `top`.
        let knee = top * 0.72, room = top - knee
        func shape(_ x: Float) -> Float {
            let size = abs(x)
            guard size > knee else { return x }
            return (x < 0 ? -1 : 1) * (knee + room * tanh((size - knee) / room))
        }
        var samples = [Int16](repeating: 0, count: count * 2)
        let edge = Int(0.03 * sampleRate), tail = Int(1.8 * sampleRate)
        var grain = Hiss(4242)
        for index in 0..<count {
            // Both ends come to exactly nothing, so any piece can follow any other without a step.
            let near = Float(min(index, edge)) / Float(edge), far = Float(min(count - 1 - index, tail)) / Float(tail)
            let gain = lift * near * far * far
            let dither = gain > 0 ? (grain.next() + grain.next()) * 0.5 : 0
            samples[index * 2] = Int16(max(-32_767, min(32_767, (shape(tape.left[index] * gain) * 32_767 + dither).rounded())))
            samples[index * 2 + 1] = Int16(max(-32_767, min(32_767, (shape(tape.right[index] * gain) * 32_767 + dither).rounded())))
        }
        return Recording(samples: samples)
    }
}

/// A small wooden room: eight echoes feeding one another, each a little duller every time round.
private struct Room {
    func add(to tape: Tape) {
        let lengths = [1433, 1601, 1867, 2053, 2251, 2399, 2617, 2797]
        let size = 4096, mask = size - 1, wait = 860
        var lines = [Float](repeating: 0, count: size * 8), dull = [Float](repeating: 0, count: 8), early = [Float](repeating: 0, count: size)
        // Each time round, a longer echo loses more, so they all die away together in about a second and a half.
        let keep = lengths.map { Float(pow(10, -3 * Double($0) / sampleRate / 1.5)) }
        var low = Filter(180)
        lines.withUnsafeMutableBufferPointer { lines in
            for index in 0..<tape.count {
                let at = index & mask
                // Low notes would only make the room boom.
                early[at] = low.run(tape.send[index]).high
                let dry = early[(index - wait) & mask]
                var sum: Float = 0
                var outs: (Float, Float) = (0, 0)
                var taps = SIMD8<Float>.zero
                for line in 0..<8 {
                    let x = lines[line * size + ((index - lengths[line]) & mask)]
                    dull[line] += (x - dull[line]) * 0.60
                    taps[line] = dull[line] * keep[line]
                    sum += taps[line]
                    if line % 2 == 0 { outs.0 += line % 4 == 0 ? taps[line] : -taps[line] } else { outs.1 += line % 4 == 1 ? taps[line] : -taps[line] }
                }
                let mixed = sum * 0.25
                for line in 0..<8 { lines[line * size + at] = dry * (line % 3 == 0 ? 0.5 : -0.5) + taps[line] - mixed }
                let first = early[(index - 311) & mask] * 0.20, second = early[(index - 523) & mask] * 0.16
                tape.left[index] += outs.0 * 0.62 + first
                tape.right[index] += outs.1 * 0.62 + second
            }
        }
    }
}
