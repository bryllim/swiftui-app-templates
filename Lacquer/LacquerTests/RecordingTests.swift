import Foundation
import Testing
@testable import Lacquer

/// The music as samples. Nothing here goes near a speaker.
struct RecordingTests {
    /// One from each record, because playing in all of them takes a minute.
    private static let tracks = Catalogue.albums.map { $0.tracks[1] }

    @Test(arguments: tracks) func itIsTheSameEveryTimeAndNeverTooLoud(track: Track) async throws {
        let first = try #require(await RecordingRoom().reel(for: track)), again = try #require(await RecordingRoom().reel(for: track))
        #expect(first.frames == again.frames && memcmp(first.samples, again.samples, first.frames * 4) == 0)
        #expect(abs(Double(first.frames) / 44_100 - track.seconds) < 0.1)
        var top = 0, sum = 0.0
        for index in 0..<(first.frames * 2) {
            let sample = abs(Int(first.samples[index]))
            top = max(top, sample)
            sum += Double(sample * sample)
        }
        #expect(top < 30_000 && top > 8000, "a peak of \(top)")
        #expect((sum / Double(first.frames * 2)).squareRoot() > 1200)
        for index in [0, 1, first.frames * 2 - 2, first.frames * 2 - 1] { #expect(abs(first.samples[index]) < 40, "it begins and ends in silence") }
    }

    @Test func twoTracksHaveDifferentGrooves() async throws {
        let shapes = try await grooves()
        for (index, one) in shapes.enumerated() {
            #expect(one.max() ?? 0 > 0.7, "somewhere it is loud")
            #expect((one.max() ?? 0) - (one.min() ?? 0) > 0.5, "and somewhere it is not")
            for other in shapes[(index + 1)...] {
                let apart = zip(one, other).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(one.count)
                #expect(apart > 0.08, "\(apart) of the height apart")
            }
        }
    }

    private func grooves() async throws -> [[Double]] {
        var shapes: [[Double]] = []
        for track in Self.tracks.prefix(4) {
            let envelope = await RecordingRoom().envelope(of: track)
            try #require(!envelope.isEmpty)
            shapes.append(GrooveShape.swings(envelope, count: 180).map(Double.init))
        }
        return shapes
    }

    @Test func aGrooveIsFlatUntilItIsKnown() { #expect(GrooveShape.swings([], count: 12) == Array(repeating: 0, count: 12)) }

    // MARK: The needle

    private struct Heard {
        var step: Float = 0
        var peak: Float = 0
        private var last: Float = 0

        mutating func listen(_ line: DeckLine, seconds: Double) {
            var left = [Float](repeating: 0, count: 512), right = left
            for _ in 0..<Int(seconds * 44_100 / 512) {
                line.fill(&left, &right, count: 512)
                for sample in left {
                    step = max(step, abs(sample - last))
                    peak = max(peak, abs(sample))
                    last = sample
                }
            }
        }
    }

    /// The largest step from one sample to the next in the music itself.
    private func step(in reel: Reel) -> Float {
        (1..<reel.frames).reduce(0) { max($0, abs(Float(reel.samples[$1 * 2]) - Float(reel.samples[$1 * 2 - 2]))) } / 32_768
    }

    /// Moving the needle, changing speed and turning by hand may never take a longer step than the music does by itself, going that fast.
    @Test func nothingClicksWhateverTheNeedleDoes() async throws {
        let room = RecordingRoom(), album = Catalogue.longField
        let first = try #require(await room.reel(for: album.tracks[0])), second = try #require(await room.reel(for: album.tracks[1]))
        let line = DeckLine(), music = max(step(in: first), step(in: second)) * 1.1
        #expect(music < 0.25, "quiet enough at the top for a cut to show")

        var heard = Heard()
        func hear(_ what: String, _ seconds: Double, speed: Float = 1, _ change: () -> Void) -> Float {
            change()
            heard.step = 0
            heard.listen(line, seconds: seconds)
            #expect(heard.step <= music * speed, "\(what): \(heard.step) and not \(music * speed)")
            return heard.peak
        }
        #expect(hear("needle up", 0.2) { line.load(first, at: 30 * 44_100) } == 0)
        #expect(hear("needle down", 2) { line.setDown(true) } > 0.05)
        for seconds in [60.0, 12, 48, 47.9] { _ = hear("to \(seconds)", 0.7) { line.move(to: seconds * 44_100) } }
        _ = hear("to 45", 1, speed: 1.35) { line.setSpeed(1.35) }
        for hand in [0.0, -2, 3, 0.2] { _ = hear("by hand at \(hand)", 0.4, speed: 3) { line.setHand(hand) } }
        _ = hear("let go", 1, speed: 3) { line.setHand(nil) }
        _ = hear("another record", 3, speed: 1.35) { line.load(second, at: 0) }
        #expect(hear("lifted", 0.5, speed: 1.35) { line.setDown(false) } <= 1)
        var after = Heard()
        after.listen(line, seconds: 0.5)
        #expect(after.peak < 0.001, "lifted is silent")
    }

    /// Noise that reaches the very top is heard as spitting. One sample to the next, that is a step of nearly the whole scale.
    @Test func brightIsNotHarsh() async throws {
        for album in Catalogue.albums {
            let reel = try #require(await RecordingRoom().reel(for: album.tracks[0]))
            #expect(step(in: reel) < 0.6, "\(album.title): \(step(in: reel))")
        }
    }

    @Test func theEndIsReportedOnce() async throws {
        let track = Catalogue.lamplit.tracks[0], reel = try #require(await RecordingRoom().reel(for: track)), line = DeckLine()
        line.load(reel, at: Double(reel.frames) - 22_050)
        line.setDown(true)
        var heard = Heard()
        heard.listen(line, seconds: 2)
        #expect(line.takeEnd())
        #expect(!line.takeEnd())
    }

    @Test func onlyAFewRecordingsAreKept() async {
        let room = RecordingRoom()
        for track in Catalogue.lamplit.tracks.prefix(4) { _ = await room.reel(for: track) }
        #expect(await room.count == 3)
    }
}
