import Foundation

/// Chords, bass, pad and brushes.
extension Writer {
    // MARK: Chords

    /// Close voicings that move as little as possible from one chord to the next.
    func voicing(_ chord: Chord, after last: [Int], around centre: Int) -> [Int] {
        let wanted = Array(chord.tones.prefix(4)).map { ($0 + chord.root) % 12 }
        var best: (cost: Double, notes: [Int]) = (.infinity, [])
        for turn in wanted.indices {
            let order = wanted.sorted()
            let rotated = Array(order[turn...] + order[..<turn])
            for floor in stride(from: centre - 20, through: centre, by: 1) where floor % 12 == rotated[0] {
                var notes = [floor]
                for pitch in rotated.dropFirst() {
                    let from = notes[notes.count - 1]
                    notes.append(from + (pitch - from % 12 + 12) % 12)
                }
                // Letting the second voice from the top fall an octave opens the chord out.
                for isOpen in [false, true] {
                    var spread = notes
                    if isOpen, spread.count > 3 { spread[spread.count - 2] -= 12; spread.sort() }
                    guard let low = spread.first, let high = spread.last, low >= 48, high <= 74 else { continue }
                    let middle = Double(spread.reduce(0, +)) / Double(spread.count)
                    var cost = abs(middle - Double(centre)) * 0.35
                    // Seconds low down turn to mud.
                    for (a, b) in zip(spread, spread.dropFirst()) where b - a < 3 && a < 57 { cost += 3 }
                    if spread.count == last.count { cost += Double(zip(spread, last).reduce(0) { $0 + abs($1.0 - $1.1) }) }
                    if cost < best.cost { best = (cost, spread) }
                }
            }
        }
        return best.notes
    }

    mutating func writeChords() {
        var last: [Int] = []
        let beats = Double(piece.beats)
        for bar in bars {
            let share = beats / Double(bar.chords.count)
            for (index, chord) in bar.chords.enumerated() {
                let voices = voicing(chord, after: last, around: 60)
                guard !voices.isEmpty else { continue }
                last = voices
                let start = bar.start + Double(index) * share, force = level(bar) * 0.86
                if bar.isEnding {
                    if bar.place == bar.count - 2 { strike(voices + [voices[0] + 24], at: start, for: beats * 2.2, force: force * 0.9, roll: 0.06) }
                    continue
                }
                switch piece.feel {
                case .held: held(voices, bar, start, share, force)
                case .broken: broken(voices, bar, start, share, force)
                case .leaning: leaning(voices, bar, start, share, force)
                case .waltz: waltz(voices, bar, start, share, force)
                }
            }
        }
    }

    private mutating func strike(_ voices: [Int], at beat: Double, for beats: Double, force: Double, roll: Double = 0.012) {
        for (index, pitch) in voices.enumerated() {
            // The top of a chord carries it; the middle sits back.
            let weight = index == voices.count - 1 ? 1 : 0.84
            add(piece.chords, .chords, at: beat, for: beats, pitch: pitch, force: force * weight + chance.swing(0.03),
                late: Double(index) * roll + chance.next() * 0.006)
        }
    }

    private mutating func held(_ voices: [Int], _ bar: Bar, _ start: Double, _ share: Double, _ force: Double) {
        if share >= 4, bar.place % 2 == 1, bar.section != .intro {
            strike(voices, at: start, for: 2.5, force: force)
            strike(Array(voices.suffix(3)), at: start + 2.5, for: 1.5, force: force * 0.72)
        } else {
            strike(voices, at: start, for: share, force: force, roll: bar.section == .intro ? 0.04 : 0.014)
        }
    }

    private mutating func broken(_ voices: [Int], _ bar: Bar, _ start: Double, _ share: Double, _ force: Double) {
        let ladder = voices + [voices[0] + 12]
        let shapes: [[Int]] = [[0, 2, 1, 3, 2, 4, 3, 1], [0, 1, 2, 3, 4, 3, 2, 1], [0, 2, 3, 4, 2, 3, 1, 2]]
        let shape = shapes[(bar.place / 2 + bar.pass) % shapes.count]
        let steps = Int(share * 2)
        for step in 0..<steps {
            // Leaving a gap now and then lets the pattern breathe.
            if step > 2, chance.chance(0.12) { continue }
            let accent = step == 0 ? 1.0 : step % 2 == 0 ? 0.86 : 0.74
            add(piece.chords, .chords, at: start + Double(step) / 2, for: min(2, share - Double(step) / 2 + 0.6),
                pitch: ladder[shape[step % shape.count] % ladder.count], force: force * accent + chance.swing(0.03))
        }
    }

    private mutating func leaning(_ voices: [Int], _ bar: Bar, _ start: Double, _ share: Double, _ force: Double) {
        let hits: [(Double, Double)] = share < 4 ? [(0, 1.4), (1.5, 0.5)] : bar.place % 2 == 0 ? [(0, 1.4), (1.5, 1.3), (3, 0.9)] : [(1, 1.3), (2.5, 1.4)]
        for (index, hit) in hits.enumerated() where hit.0 < share {
            strike(index == 0 ? voices : Array(voices.suffix(3)), at: start + hit.0, for: hit.1, force: force * (index == 0 ? 1 : 0.8), roll: 0.008)
        }
    }

    private mutating func waltz(_ voices: [Int], _ bar: Bar, _ start: Double, _ share: Double, _ force: Double) {
        guard share >= 2 else { return strike(voices, at: start, for: share, force: force) }
        strike(voices, at: start + 1, for: 0.95, force: force * 0.86)
        // The third beat is the lighter one, and sometimes is not played at all.
        if bar.place % 4 != 3 { strike(Array(voices.suffix(3)), at: start + 2, for: 0.9, force: force * 0.70) }
    }

    // MARK: Bass

    private func low(_ pitch: Int, near last: Int?) -> Int {
        let choices = stride(from: 28 + (pitch - 28 % 12 + 12) % 12, through: 50, by: 12).filter { $0 >= 31 }
        return choices.min { abs($0 - (last ?? 39)) + abs($0 - 39) / 2 < abs($1 - (last ?? 39)) + abs($1 - 39) / 2 } ?? 36
    }

    mutating func writeBass() {
        var last: Int?
        let beats = Double(piece.beats)
        for (number, bar) in bars.enumerated() where !(bar.section == .intro && bar.place < 2) {
            let share = beats / Double(bar.chords.count)
            for (index, chord) in bar.chords.enumerated() {
                let start = bar.start + Double(index) * share, root = low(chord.bass, near: last), force = level(bar)
                last = root
                if bar.isEnding {
                    if bar.place == bar.count - 2 { add(.bass, .bass, at: start, for: beats * 2, pitch: root, force: force) }
                    continue
                }
                let fifth = chord.notes.contains((chord.root + 7) % 12) ? low((chord.root + 7) % 12, near: root) : root
                guard share >= 4, bar.section != .intro else {
                    add(.bass, .bass, at: start, for: share * 0.96, pitch: root, force: force)
                    continue
                }
                switch piece.feel {
                case .leaning:
                    add(.bass, .bass, at: start, for: 1.4, pitch: root, force: force)
                    add(.bass, .bass, at: start + 1.5, for: 0.5, pitch: root, force: force * 0.62)
                    add(.bass, .bass, at: start + 2, for: 1.4, pitch: fifth, force: force * 0.9)
                default:
                    let isLong = bar.place % 4 == 0 || chance.chance(0.3)
                    add(.bass, .bass, at: start, for: isLong ? 3.4 : 2.4, pitch: root, force: force)
                    if !isLong { add(.bass, .bass, at: start + 2.5, for: 0.9, pitch: fifth, force: force * 0.74) }
                }
                // Step into the next chord from just beside it, using a note that belongs here.
                if chance.chance(0.45), number + 1 < bars.count, let next = bars[number + 1].chords.first {
                    let goal = low(next.bass, near: root), scale = Set(chord.scale(in: piece.key))
                    if goal != root, let step = [goal - 2, goal - 1, goal + 1, goal + 2].first(where: { scale.contains(($0 + 120) % 12) }) {
                        add(.bass, .bass, at: start + 3.5, for: 0.5, pitch: step, force: force * 0.66)
                    }
                }
            }
        }
    }

    // MARK: Pad

    mutating func writePad() {
        var last: [Int] = []
        let beats = Double(piece.beats)
        for bar in bars where bar.section != .intro || bar.place >= 2 {
            // The first time through is left bare, so there is somewhere to go.
            if bar.section == .head, bar.pass == 0 { continue }
            let share = beats / Double(bar.chords.count)
            for (index, chord) in bar.chords.enumerated() {
                let voices = voicing(chord, after: last, around: 63)
                guard !voices.isEmpty else { continue }
                last = voices
                if bar.isEnding, bar.place != bar.count - 2 { continue }
                for pitch in voices {
                    add(.pad, .pad, at: bar.start + Double(index) * share, for: bar.isEnding ? beats * 1.6 : share, pitch: pitch, force: level(bar) * 0.8)
                }
            }
        }
    }

    // MARK: Time

    mutating func writeTime() {
        for bar in bars where bar.section != .intro && !bar.isEnding {
            let isFirstPass = bar.section == .head && bar.pass == 0
            if isFirstPass, bar.place < 4 { continue }
            let force = level(bar)
            for beat in 0..<piece.beats {
                let at = bar.start + Double(beat), isBack = piece.beats == 4 ? beat % 2 == 1 : beat > 0
                add(.brushSweep, .time, at: at, for: 0.9, pitch: 60, force: force * (isBack ? 0.62 : 0.42) + chance.swing(0.04))
                if isBack { add(.brushTap, .time, at: at, for: 0.2, pitch: 60, force: force * 0.72 + chance.swing(0.05)) }
                if piece.time == .brushes, chance.chance(isBack ? 0.34 : 0.16) {
                    add(.brushTap, .time, at: at + 0.5, for: 0.1, pitch: 60, force: force * 0.34)
                }
                if piece.time == .pulse { add(.brushTap, .time, at: at + 0.5, for: 0.1, pitch: 60, force: force * 0.30) }
                // The hat breathes on the offbeats, and closes on the backbeat with the brush.
                if piece.time == .pulse || piece.beats == 4 || beat > 0 { add(.hat, .time, at: at + 0.5, for: 0.16, pitch: 60, force: force * (isBack ? 0.52 : 0.72) * (piece.time == .pulse ? 0.95 : 1.1) + chance.swing(0.06)) }
                add(.hat, .time, at: at, for: isBack ? 0.05 : 0.09, pitch: 60, force: force * (isBack ? 0.86 : 0.40) + chance.swing(0.05))
            }
            add(.thump, .time, at: bar.start, for: 0.4, pitch: 36, force: force * 0.8)
            if piece.beats == 4, piece.time == .pulse || bar.place % 2 == 1 {
                add(.thump, .time, at: bar.start + 2.5, for: 0.4, pitch: 36, force: force * 0.55)
            }
        }
    }
}
