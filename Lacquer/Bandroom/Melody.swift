import Foundation

/// The tune. A piece brings two short ideas of its own; everything after that is what players do with
/// ideas: say them, say them again a step away, answer them, and land.
extension Writer {
    struct Step {
        /// Beats from the start of the phrase.
        var start: Double
        var length: Double
        /// Scale steps above the home note. Nil is a rest.
        var degree: Int?
    }

    /// Reads "5:1.5 6:.5 1':2". Numbers are steps of the scale from 1 to 7.
    static func read(_ text: String) -> [Step] {
        var steps: [Step] = [], at = 0.0
        for word in text.split(whereSeparator: { $0 == " " || $0 == "|" }) {
            let parts = word.split(separator: ":")
            guard parts.count == 2, let length = Double(parts[1].hasPrefix(".") ? "0" + parts[1] : String(parts[1])) else { continue }
            let name = parts[0]
            var degree = name.first?.wholeNumberValue.map { $0 - 1 }
            for mark in name.dropFirst() { degree = degree.map { mark == "'" ? $0 + 7 : mark == "," ? $0 - 7 : $0 } }
            steps.append(Step(start: at, length: length, degree: name == "-" ? nil : degree))
            at += length
        }
        return steps
    }

    /// The note of home nearest the middle of the lead's range.
    private var home: Int {
        let centre = piece.lead == .nylon ? 65 : 66
        return (centre - 6...centre + 5).first { $0 % 12 == piece.key.root } ?? centre
    }

    private var range: ClosedRange<Int> { home - 8...min(home + 17, 84) }

    private func pitch(_ degree: Int) -> Int {
        let octave = Int((Double(degree) / 7).rounded(.down))
        return home + octave * 12 + piece.key.steps[degree - octave * 7]
    }

    /// The nearest note to `pitch` whose name is in `names`, searching outwards.
    private func nearest(_ pitch: Int, in names: Set<Int>) -> Int {
        // Out of reach of the instrument, the same note is found an octave away.
        var pitch = pitch
        while pitch > range.upperBound { pitch -= 12 }
        while pitch < range.lowerBound { pitch += 12 }
        for distance in 0...6 {
            for candidate in [pitch - distance, pitch + distance] where names.contains((candidate + 120) % 12) && range.contains(candidate) { return candidate }
        }
        return pitch
    }

    /// Notes that sound settled when held over a chord. The plain root is left to the bass in a tune this slow, except at home.
    private func restful(_ chord: Chord) -> Set<Int> {
        var notes = Set(chord.tones.map { ($0 + chord.root) % 12 })
        if chord.root == piece.key.root { notes.insert(chord.root) }
        return notes
    }

    private func bar(at beat: Double) -> Bar? {
        let index = Int(beat) / piece.beats
        return bars.indices.contains(index) ? bars[index] : nil
    }

    private func chord(at beat: Double) -> Chord? {
        bar(at: beat).map { $0.chord(at: beat - $0.start, of: piece.beats) }
    }

    mutating func writeMelody() {
        let motif = Self.read(piece.motif), answer = Self.read(piece.answer)
        var start = 0
        while start < bars.count {
            let first = bars[start]
            var phrase: [Phrase] = []
            switch first.section {
            case .intro: phrase = []
            case .outro: phrase = [Phrase(bar: 0, steps: Array(motif.prefix(4)), shift: 0, isSoft: true)]
            case .head, .solo:
                for block in stride(from: 0, to: first.count, by: 8) {
                    phrase += [Phrase(bar: block, steps: motif, shift: 0), Phrase(bar: block + 2, steps: motif, shift: nil),
                               Phrase(bar: block + 4, steps: answer, shift: 0), Phrase(bar: block + 6, steps: motif, shift: nil, lands: true)]
                }
            case .bridge:
                for block in stride(from: 0, to: first.count, by: 8) {
                    phrase += [Phrase(bar: block, steps: answer, shift: 2), Phrase(bar: block + 2, steps: answer, shift: nil),
                               Phrase(bar: block + 4, steps: Self.turnedOver(motif), shift: 3), Phrase(bar: block + 6, steps: answer, shift: nil, lands: true)]
                }
            }
            var last = home + 7
            for line in phrase where line.bar < first.count { last = play(line, from: first, after: last) }
            start += first.count
        }
        settle()
    }

    private struct Phrase {
        var bar: Int
        var steps: [Step]
        /// How many steps of the scale to move the idea. Nil chooses the move that suits the chords best.
        var shift: Int?
        /// Ends the section: the second bar is one long note.
        var lands = false
        var isSoft = false
    }

    /// The same shape upside down, about its first note.
    private static func turnedOver(_ steps: [Step]) -> [Step] {
        guard let pivot = steps.first(where: { $0.degree != nil })?.degree else { return steps }
        return steps.map { Step(start: $0.start, length: $0.length, degree: $0.degree.map { 2 * pivot - $0 }) }
    }

    private mutating func play(_ phrase: Phrase, from first: Bar, after last: Int) -> Int {
        let origin = first.start + Double(phrase.bar * piece.beats), beats = Double(piece.beats)
        var steps = phrase.steps
        if phrase.lands {
            steps = steps.filter { $0.start < beats }
            steps.append(Step(start: beats, length: beats * 0.8, degree: steps.last { $0.degree != nil }?.degree ?? 0))
        }
        let shift = phrase.shift ?? bestShift(steps, from: origin, after: last)
        var last = last
        let isRepeat = first.pass > 0 || first.section == .solo
        if isRepeat { steps = ornamented(steps) }
        for (index, step) in steps.enumerated() {
            guard let degree = step.degree, step.start < Double(min(2, first.count - phrase.bar) * piece.beats) else { continue }
            let at = origin + step.start
            guard let chord = chord(at: at), let bar = bar(at: at) else { continue }
            var note = nearest(pitch(degree + shift), in: Set(chord.scale(in: piece.key)))
            let isHeld = step.length >= 1, isStrong = step.start.truncatingRemainder(dividingBy: 2) == 0
            if isHeld || isStrong { note = nearest(note, in: restful(chord)) }
            // A held note that outlasts its chord has to suit the next one as well.
            if step.length > 1.5, let next = self.chord(at: at + step.length - 0.25), next != chord {
                let both = restful(chord).intersection(restful(next).union(next.scale(in: piece.key)))
                if !both.isEmpty { note = nearest(note, in: both) }
            }
            if note == last, index > 0, !isHeld { note = nearest(note + (chance.chance(0.5) ? 2 : -2), in: Set(chord.scale(in: piece.key))) }
            last = note
            let accent = isStrong ? 0.06 : step.start.truncatingRemainder(dividingBy: 1) == 0 ? 0.02 : -0.04
            let height = Double(note - home) * 0.006
            // A note on its way between two others is leaned on less, so that the chord under it still speaks.
            let passing = !isHeld && !chord.notes.contains((note + 120) % 12) ? -0.10 : 0
            let force = (level(bar) + 0.10 + accent + height + passing + chance.swing(0.03)) * (phrase.isSoft ? 0.8 : 1)
            // A touch behind the beat.
            add(piece.lead, .melody, at: at, for: step.length * 0.97, pitch: note, force: force, late: 0.008 + chance.next() * 0.008)
            harmonise(note, step: step, at: at, in: bar, chord: chord, force: force)
        }
        return last
    }

    /// The last time round, held notes gain a quiet companion below.
    private mutating func harmonise(_ note: Int, step: Step, at beat: Double, in bar: Bar, chord: Chord, force: Double) {
        guard bar.section == .head, bar.pass >= 2 || (bar.pass == 1 && bar.place >= 4), step.length >= 1, chance.chance(0.6) else { return }
        let under = (3...9).map { note - $0 }.first { restful(chord).contains(($0 + 120) % 12) }
        if let under { add(piece.lead, .melody, at: beat, for: step.length * 0.9, pitch: under, force: force * 0.62, late: 0.022) }
    }

    /// Tries the idea a few steps either way and keeps the place where most of it already fits.
    private func bestShift(_ steps: [Step], from origin: Double, after last: Int) -> Int {
        var best = (score: -Double.infinity, shift: 0)
        for shift in [-1, 1, -2, 2, 0, -3] {
            var score = -abs(Double(shift)) * 0.15 - (shift == 0 ? 0.8 : 0)
            // A phrase should pick up near where the last one was put down.
            if let first = steps.first(where: { $0.degree != nil })?.degree { score -= Double(max(abs(pitch(first + shift) - last) - 4, 0)) * 0.3 }
            for step in steps {
                guard let degree = step.degree, let chord = chord(at: origin + step.start) else { continue }
                let name = (pitch(degree + shift) + 120) % 12
                if restful(chord).contains(name) { score += step.length }
                else if !chord.scale(in: piece.key).contains(name) { score -= step.length * 1.5 }
                if !range.contains(pitch(degree + shift)) { score -= 3 }
            }
            if score > best.score { best = (score, shift) }
        }
        return best.shift
    }

    /// Small liberties for a second hearing: a passing note inside a skip, a note that comes in early.
    private mutating func ornamented(_ steps: [Step]) -> [Step] {
        var result: [Step] = []
        for (index, step) in steps.enumerated() {
            guard let degree = step.degree, index + 1 < steps.count, let next = steps[index + 1].degree else { result.append(step); continue }
            let skip = next - degree
            if abs(skip) == 2, step.length >= 1, chance.chance(0.45) {
                result.append(Step(start: step.start, length: step.length - 0.5, degree: degree))
                result.append(Step(start: step.start + step.length - 0.5, length: 0.5, degree: degree + skip / 2))
            } else if index > 0, step.length >= 1.5, step.start >= 1, step.start.truncatingRemainder(dividingBy: 1) == 0, chance.chance(0.25),
                      let before = result.last, before.length >= 1 {
                result[result.count - 1].length -= 0.5
                result.append(Step(start: step.start - 0.5, length: step.length + 0.5, degree: degree))
            } else {
                result.append(step)
            }
        }
        return result
    }

    /// The very last word: home, held over the last chord, once everyone else has stopped moving.
    private mutating func settle() {
        guard let bar = bars.last(where: { $0.isEnding && $0.place == $0.count - 2 }) else { return }
        let last = notes.last { $0.part == .melody }?.pitch ?? home
        let isMinor = piece.key.mode == .minor || piece.key.mode == .dorian
        let rest: Set<Int> = [piece.key.root, (piece.key.root + (isMinor ? 3 : 4)) % 12, (piece.key.root + 7) % 12]
        add(piece.lead, .melody, at: bar.start + 0.5, for: Double(piece.beats) * 1.4, pitch: nearest(last, in: rest), force: level(bar) * 0.95)
    }
}
