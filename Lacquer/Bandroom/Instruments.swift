import Foundation

/// The players. Each writes one note onto the tape and is done with it.
struct Instruments {
    let tape: Tape
    private let sine: UnsafePointer<Float>

    init(_ tape: Tape, sine: UnsafePointer<Float>) { (self.tape, self.sine) = (tape, sine) }

    func play(_ note: Note, seat: Seat, number: Int) {
        switch note.voice {
        case .tines: tines(note, seat)
        case .felt: felt(note, seat, number)
        case .nylon: nylon(note, seat, number)
        case .mallet: mallet(note, seat)
        case .pad: pad(note, seat, number)
        case .bass: bass(note, seat, number)
        case .brushSweep: sweep(note, seat, number)
        case .brushTap: tap(note, seat, number)
        case .hat: hat(note, seat, number)
        case .thump: thump(note, seat)
        }
    }

    /// Runs `sample` from the note's start until it has died away. `index` counts from the note's own beginning.
    @inline(__always) private func roll(_ note: Note, seconds: Double, _ seat: Seat, _ sample: (_ index: Int) -> (Float, Float)) {
        let start = Int(note.start * sampleRate), count = min(Int(seconds * sampleRate), tape.count - start)
        guard start >= 0, count > 0 else { return }
        let left = seat.left, right = seat.right, send = seat.send * seat.gain
        // Whatever is left at the end is faded over the last few milliseconds, so a note never stops on a step.
        let tail = min(600, count)
        for index in 0..<count {
            var (l, r) = sample(index)
            if index > count - tail { let f = Float(count - index) / Float(tail); (l, r) = (l * f, r * f) }
            tape.left[start + index] += l * left
            tape.right[start + index] += r * right
            tape.send[start + index] += (l + r) * 0.5 * send
        }
    }

    /// A metal tine struck by a soft hammer, heard through its own small amplifier: one sine bending another.
    private func tines(_ note: Note, _ seat: Seat) {
        let frequency = hertz(note.pitch), force = Float(note.force)
        let turn = Float(frequency / sampleRate), ring = 2.4 * pow(262 / frequency, 0.5)
        let body = fade(ring), quick = fade(0.35), bell = fade(0.16), release = fade(0.11)
        let held = Int(note.length * sampleRate)
        let bite = force * force * 2.0 * Float(pow(330 / frequency, 0.35)), attack = 1 / Float(0.0025 * sampleRate)
        let high: Float = frequency * 7 < 7000 ? 7 : 4
        var (level, bend, chime): (Float, Float, Float) = (1, 1, 1)
        var phase: Float = 0, tick: Float = 1, hiss = Hiss(UInt64(note.pitch) &* 97 &+ UInt64(note.start * 1000)), tip = Filter(3800, q: 0.55)
        let click = fade(0.006)
        let sway = Float(4.6 / sampleRate), swayAt = Float((note.start * 4.6).truncatingRemainder(dividingBy: 1))
        roll(note, seconds: note.length + 0.7, seat) { index in
            level *= index > held ? release : body
            bend *= quick
            chime *= bell
            phase += turn
            if phase >= 1 { phase -= 1 }
            let modulator = Wave.read(sine, phase)
            let tone = Wave.read(sine, phase + modulator * (bite * (0.10 + 0.26 * bend)))
            let ping = Wave.read(sine, phase * high) * chime * force * force * 0.16
            tick *= click
            // The rubber tip meeting the metal.
            let touch = tick > 0.001 ? tip.run(hiss.next()).high * tick * force * 0.34 : 0
            let y = ((tone * 0.92 + ping) * level + touch) * min(Float(index) * attack, 1) * (0.35 + force * 0.65)
            // The stage piano's slow drift from side to side.
            let drift = Wave.read(sine, swayAt + Float(index) * sway) * 0.16
            return (y * (1 - drift), y * (1 + drift))
        }
    }

    /// Strings behind felt: a stack of slightly sharp partials, the upper ones brief, and a little of the hammer.
    private func felt(_ note: Note, _ seat: Seat, _ number: Int) {
        let frequency = hertz(note.pitch), force = note.force
        let count = min(12, Int(9000 / frequency))
        guard count > 0 else { return }
        var turn = [SIMD2<Float>](), state = [SIMD2<Float>](), level = [Float](), dying = [Float]()
        for partial in 1...count {
            let n = Double(partial), f = frequency * n * (1 + 0.00035 * n * n).squareRoot()
            let angle = 2 * .pi * f / sampleRate
            turn.append([Float(cos(angle)), Float(sin(angle))])
            state.append([1, 0])
            // Felt rounds off the top, less so when played firmly.
            let bright = exp(-n * (0.86 - force * 0.42)) / 0.55
            // The hammer meets the string an eighth of the way along, which silences every eighth partial.
            level.append(Float(bright * abs(sin(n * .pi * 0.125 + 0.35))))
            dying.append(fade(3.0 * pow(262 / frequency, 0.6) / (0.55 + 0.45 * n)))
        }
        var hiss = Hiss(UInt64(number) &+ 77), knock = Filter(420, q: 0.8), cloth = Filter(3400, q: 0.5)
        let thud = fade(0.018), release = fade(0.16), held = Int(note.length * sampleRate), attack = 1 / Float(0.004 * sampleRate)
        var (hammer, damper): (Float, Float) = (1, 1)
        let strength = Float(0.30 + force * 0.70)
        roll(note, seconds: note.length + 0.9, seat) { index in
            var y: Float = 0
            for p in 0..<count {
                let s = state[p], t = turn[p]
                state[p] = [s.x * t.x - s.y * t.y, s.x * t.y + s.y * t.x]
                level[p] *= dying[p]
                y += state[p].y * level[p]
            }
            if index > held { damper *= release }
            hammer *= thud
            // The hammer is wood under cloth: a knock, and a brush of the cloth against the strings.
            let x = hiss.next(), wood = knock.run(x).low * hammer * 0.35 + cloth.run(x).high * hammer * 0.150
            y = (y + wood) * damper * strength * min(Float(index) * attack, 1)
            return (y, y)
        }
    }

    /// A string modelled as a loop: a burst of noise goes round, losing its edge each time.
    private func nylon(_ note: Note, _ seat: Seat, _ number: Int) {
        let frequency = hertz(note.pitch), period = sampleRate / frequency - 0.5
        let size = Int(period), part = Float(period - Double(size)), force = Float(note.force)
        guard size > 4 else { return }
        var string = [Float](repeating: 0, count: size + 1)
        var hiss = Hiss(UInt64(number) &* 31 &+ 5), finger = Filter(1500 + Double(force) * 4600, q: 0.6)
        for _ in 0..<200 { _ = finger.run(hiss.next()) }
        for index in 0..<size { string[index] = finger.run(hiss.next()).low }
        // A finger plucks away from the end, which hollows the tone. Taking the average out keeps the loop from drifting.
        let gap = max(size / 5, 1), copy = string
        for index in 0..<size { string[index] = copy[index] - 0.7 * copy[(index + size - gap) % size] }
        let average = string.reduce(0, +) / Float(size), peak = string.map { abs($0 - average) }.max() ?? 1
        for index in 0..<size { string[index] = (string[index] - average) / max(peak, 0.01) }
        let keep = Float(pow(0.001, 1 / (frequency * (2.6 + 320 / frequency)))), release = fade(0.09), held = Int(note.length * sampleRate) + 2000
        var at = 0, last: Float = 0, damper: Float = 1
        var air = Filter(105, q: 2.2), wood = Filter(215, q: 1.8)
        // The nail brushes the string as it leaves. It has a body and a lid: left as plain noise it reaches up to where it only spits.
        var nail = Filter(4700, q: 0.7), lid = Filter(8200, q: 0.6), tick: Float = 1
        let flick = fade(0.014 + 0.006 * (1 - note.force))
        let strength = (0.35 + force * 0.65) * 0.62
        roll(note, seconds: note.length + 1.0, seat) { index in
            let next = at + 1 >= size ? 0 : at + 1
            let here = string[at] + (string[next] - string[at]) * part
            string[at] = (here * 0.52 + last * 0.48) * keep
            last = here
            at = next
            if index > held { damper *= release }
            tick *= flick
            let scrape = tick > 0.001 ? lid.run(nail.run(hiss.next()).band).low * tick * (0.20 + force * 0.62) * min(Float(index) / 110, 1) : 0
            let y = ((here + air.run(here).band * 0.55 + wood.run(here).band * 0.35) * damper * min(Float(index) / 90, 1) + scrape) * strength
            return (y, y)
        }
    }

    /// Soft mallets on metal bars: a pure tone, its double octave, and the fans turning underneath.
    private func mallet(_ note: Note, _ seat: Seat) {
        let frequency = hertz(note.pitch), force = Float(note.force), turn = Float(frequency / sampleRate)
        let long = fade(2.6 * pow(330 / frequency, 0.4)), short = fade(0.30), tick = fade(0.035), release = fade(0.35)
        let held = Int(note.length * sampleRate) + 4000, fans = Float(4.1 / sampleRate), fanAt = Float((note.start * 4.1).truncatingRemainder(dividingBy: 1))
        var (a, b, c, damper): (Float, Float, Float, Float) = (1, 1, 1, 1)
        var phase: Float = 0
        roll(note, seconds: note.length + 1.5, seat) { index in
            a *= long
            b *= short
            c *= tick
            if index > held { damper *= release }
            phase += turn
            if phase >= 4096 { phase -= 4096 }
            let tremble = 1 - 0.13 * (0.5 + 0.5 * Wave.read(sine, fanAt + Float(index) * fans))
            let y = (Wave.read(sine, phase) * a + Wave.read(sine, phase * 3.98) * b * force * 0.22 + Wave.read(sine, phase * 9.4) * c * force * force * 0.05)
                * damper * tremble * (0.35 + force * 0.65) * min(Float(index) / 90, 1)
            return (y, y)
        }
    }

    /// Slow strings, more or less: each channel has its own slightly mistuned copy, which is what makes it wide.
    private func pad(_ note: Note, _ seat: Seat, _ number: Int) {
        let frequency = hertz(note.pitch), rise = min(0.9, note.length * 0.4), fall = 1.1
        let a = Float(frequency * 1.0016 / sampleRate), b = Float(frequency * 0.9985 / sampleRate), c = Float(frequency / sampleRate)
        var one = Float(number % 7) / 7, two = Float(number % 5) / 5, three = Float(number % 3) / 3
        let strength = Float(0.3 + note.force * 0.7), held = Float(note.length * sampleRate)
        let up = 1 / Float(rise * sampleRate), down = 1 / Float(fall * sampleRate)
        let upper: Float = frequency < 900 ? 0.22 : 0.10
        roll(note, seconds: note.length + fall, seat) { index in
            one += a; two += b; three += c
            if one >= 1 { one -= 1 }
            if two >= 1 { two -= 1 }
            if three >= 1 { three -= 1 }
            let t = Float(index), open = min(t * up, 1), close = 1 - min(max((t - held) * down, 0), 1)
            let shape = open * open * (3 - 2 * open) * close * close * strength
            let middle = Wave.read(sine, three) * 0.6
            let l = Wave.read(sine, one) * 0.7 + Wave.read(sine, one * 2) * upper + Wave.read(sine, one * 3) * upper * 0.30
            let r = Wave.read(sine, two) * 0.7 + Wave.read(sine, two * 2) * upper + Wave.read(sine, two * 3) * upper * 0.30
            return ((l + middle) * shape, (r + middle) * shape)
        }
    }

    /// Round and low. The second and third partials are there for phone speakers, which cannot reach the first.
    private func bass(_ note: Note, _ seat: Seat, _ number: Int) {
        let frequency = hertz(note.pitch), force = Float(note.force), turn = Float(frequency / sampleRate)
        let body = fade(1.9), edge = fade(0.22), release = fade(0.07), held = Int(note.length * sampleRate)
        var (level, bright, damper, phase): (Float, Float, Float, Float) = (1, 1, 1, 0)
        roll(note, seconds: note.length + 0.4, seat) { index in
            level *= body
            bright *= edge
            if index > held { damper *= release }
            phase += turn
            if phase >= 1 { phase -= 1 }
            let y = Wave.read(sine, phase) + Wave.read(sine, phase * 2) * (0.20 + 0.34 * bright) + Wave.read(sine, phase * 3) * (0.05 + 0.18 * bright * force)
            let start = min(Float(index) / 420, 1)
            let out = y * level * damper * start * start * (3 - 2 * start) * (0.45 + force * 0.55)
            return (out, out)
        }
    }

    /// Wire brushes drawn round the skin.
    private func sweep(_ note: Note, _ seat: Seat, _ number: Int) {
        var hiss = Hiss(UInt64(number) &* 131 &+ 9), tone = Filter(4300, q: 0.50), top = Filter(10_500, q: 0.6)
        let count = Float(note.length * sampleRate), strength = Float(note.force)
        roll(note, seconds: note.length, seat) { index in
            let t = Float(index) / count, shape = sin(t * .pi)
            let x = hiss.next(), y = top.run(tone.run(x).band).low * shape * shape * (1 - t * 0.4) * strength
            return (y, y)
        }
    }

    /// The same brushes let fall.
    private func tap(_ note: Note, _ seat: Seat, _ number: Int) {
        var hiss = Hiss(UInt64(number) &* 257 &+ 21), tone = Filter(2900, q: 0.6), top = Filter(9000, q: 0.6)
        let dying = fade(0.045)
        var level: Float = 1
        let strength = Float(note.force)
        roll(note, seconds: 0.30, seat) { index in
            level *= dying
            let y = top.run(tone.run(hiss.next()).band).low * level * min(Float(index) / 60, 1) * strength
            return (y, y)
        }
    }

    /// Two thin cymbals stroked with the tip of a brush: nearly all air. `length` is how long they are left open.
    private func hat(_ note: Note, _ seat: Seat, _ number: Int) {
        var hiss = Hiss(UInt64(number) &* 613 &+ 37), thin = Filter(6200, q: 0.62), top = Filter(12_500, q: 0.6)
        let dying = fade(note.length * 0.55)
        var level: Float = 1
        let strength = Float(note.force)
        roll(note, seconds: note.length * 4, seat) { index in
            level *= dying
            let y = top.run(thin.run(hiss.next()).high).low * level * min(Float(index) / 130, 1) * strength
            return (y, y)
        }
    }

    /// A big drum, barely touched.
    private func thump(_ note: Note, _ seat: Seat) {
        let dying = fade(0.13), settle = fade(0.03)
        var (level, bend, phase): (Float, Float, Float) = (1, 1, 0)
        let strength = Float(note.force)
        roll(note, seconds: 0.6, seat) { index in
            level *= dying
            bend *= settle
            phase += Float((52 + 38 * Double(bend)) / sampleRate)
            if phase >= 1 { phase -= 1 }
            let y = Wave.read(sine, phase) * level * min(Float(index) / 130, 1) * strength
            return (y, y)
        }
    }
}
