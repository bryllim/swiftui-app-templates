import Foundation

/// Turns a `Piece` into a `Score`: lays out the form, then writes each part over it.
///
/// The same piece always gives the same score. Nothing here depends on the clock or the device.
public enum Composer {
    public static func compose(_ piece: Piece) -> Score {
        var writer = Writer(piece)
        writer.writeChords()
        writer.writeBass()
        writer.writeMelody()
        if piece.hasPad { writer.writePad() }
        if piece.time != .none { writer.writeTime() }
        return writer.finish()
    }
}

/// One bar of the finished form.
struct Bar {
    var section: Piece.Section
    /// Which pass through this kind of section it belongs to.
    var pass: Int
    /// Where it is in its section, and how long the section is.
    var place: Int
    var count: Int
    var start: Double
    var chords: [Chord]
    /// The piece is slowing to a stop here.
    var isEnding = false

    /// The chord sounding a number of beats into the bar.
    func chord(at beat: Double, of beats: Int) -> Chord {
        chords[min(Int(beat / (Double(beats) / Double(chords.count))), chords.count - 1)]
    }
}

struct Writer {
    let piece: Piece
    let bars: [Bar]
    var chance: Chance
    var notes: [Note] = []
    /// Seconds at each eighth of a beat. The tempo bends, so this cannot be worked out by multiplying.
    private let clock: [Double]

    init(_ piece: Piece) {
        self.piece = piece
        chance = Chance(piece.seed)
        bars = Self.layOut(piece)
        clock = Self.clock(piece, bars: bars.count)
    }

    // MARK: Form

    private static func layOut(_ piece: Piece) -> [Bar] {
        let head = read(piece.head), bridge = read(piece.bridge)
        var bars: [Bar] = [], passes: [Piece.Section: Int] = [:]
        for section in piece.form {
            var chords: [[Chord]] = switch section {
            // The way in borrows the opening twice, so the tune arrives on ground already heard.
            case .intro: Array(head.prefix(2)) + Array(head.prefix(2))
            case .head, .solo: head
            case .bridge: bridge
            case .outro: Array(head.suffix(2))
            }
            if section == .outro, let home = home(of: piece.key) { chords += [[home], [home]] }
            let pass = passes[section, default: 0]
            passes[section] = pass + 1
            for (place, bar) in chords.enumerated() where !bar.isEmpty {
                bars.append(Bar(section: section, pass: pass, place: place, count: chords.count,
                                start: Double(bars.count * piece.beats), chords: bar, isEnding: section == .outro && place >= 2))
            }
        }
        return bars
    }

    private static func read(_ bars: [String]) -> [[Chord]] { bars.map { $0.split(separator: " ").compactMap { Chord(String($0)) } } }

    /// The chord to come to rest on.
    static func home(of key: Key) -> Chord? {
        let names = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
        let isMinor = key.mode == .minor || key.mode == .dorian
        return Chord(names[key.root % 12] + (isMinor ? "madd9" : "6/9"))
    }

    // MARK: Time

    private static func clock(_ piece: Piece, bars: Int) -> [Double] {
        let beats = bars * piece.beats, slowing = Double(piece.beats * 4)
        var times = [0.35]
        for eighth in 0..<(beats + 8) * 8 {
            let left = Double(beats) - Double(eighth) / 8
            // The last four bars broaden, slowly at first.
            let late = min(max(1 - left / slowing, 0), 1)
            times.append((times.last ?? 0) + 60 / piece.tempo / 8 * (1 + 0.42 * late * late))
        }
        return times
    }

    /// Seconds at a beat counted from the top of the piece, with the swing put in.
    func seconds(_ beat: Double) -> Double {
        let whole = beat.rounded(.down), part = beat - whole
        // The second half of a swung beat comes late, and what lies between is stretched to match.
        let turn = 0.5 + piece.swing * 0.5
        let swung = part < 0.5 ? part * 2 * turn : turn + (part - 0.5) * 2 * (1 - turn)
        let place = max(whole + swung, 0) * 8, low = min(Int(place), clock.count - 2)
        return clock[low] + (clock[low + 1] - clock[low]) * (place - Double(low))
    }

    // MARK: Writing

    mutating func add(_ voice: Voice, _ part: Note.Part, at beat: Double, for beats: Double, pitch: Int, force: Double, late: Double = 0) {
        let start = max(seconds(beat) + late + chance.swing(0.005), 0)
        let length = max(seconds(beat + beats) - seconds(beat), 0.08)
        notes.append(Note(voice: voice, start: start, length: length, pitch: pitch, force: min(max(force, 0.05), 1), part: part))
    }

    /// How strongly the whole band is playing in a bar: up towards the bridge, down at both ends.
    func level(_ bar: Bar) -> Double {
        let arc = sin(Double(bar.place) / Double(max(bar.count - 1, 1)) * .pi) * 0.07
        return switch bar.section {
        case .intro: 0.44 + Double(bar.place) * 0.015
        case .head: 0.50 + min(Double(bar.pass), 2) * 0.035 + arc
        case .solo: 0.56 + arc
        case .bridge: 0.58 + arc
        case .outro: 0.46 - Double(bar.place) * 0.04
        }
    }

    /// The notes as written, with the arrangement's rests and swells put in.
    private func arranged() -> [Note] {
        let arrangement = Arrangement(piece), starts = bars.map { seconds($0.start) }
        return notes.compactMap { note in
            // Notes are played a hair early or late, so the bar a note belongs to is the one it starts nearest the inside of.
            let index = max((starts.firstIndex { $0 > note.start + 0.06 } ?? starts.count) - 1, 0)
            let isBeforeBridge = bars[index...].first { $0.section != bars[index].section || $0.pass != bars[index].pass }?.section == .bridge
            guard let weight = arrangement.weight(of: note.part, in: bars[index], isBeforeBridge: isBeforeBridge) else { return nil }
            var note = note
            note.force = min(note.force * weight, 1)
            return note
        }
    }

    func finish() -> Score {
        let sorted = arranged().enumerated().sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }.map(\.element)
        let end = seconds(Double(bars.count * piece.beats))
        var chords: [(start: Double, chord: Chord)] = []
        for bar in bars {
            for (index, chord) in bar.chords.enumerated() {
                chords.append((seconds(bar.start + Double(index * piece.beats) / Double(bar.chords.count)), chord))
            }
        }
        return Score(notes: sorted, length: end + 3.2, chords: chords, bars: bars.map { seconds($0.start) })
    }
}
