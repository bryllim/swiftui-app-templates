import CoreGraphics
import Foundation
import Gimbal
import simd
import Testing
@testable import Meridian

struct AttitudeTests {
    private func state(_ mood: Mood, _ booked: Double = 0, _ papers: Double = 0, _ packed: Double = 0) -> GyroState {
        var state = GyroState(mood: mood)
        (state.booked, state.papers, state.packed) = (booked, papers, packed)
        return state
    }

    @Test func eachRingComesIntoLineAsItsWorkIsDone() {
        let steps = stride(from: 0.0, through: 1, by: 0.1).map { GyroAttitude(state(.planning, $0, 0.5, 0.5)).angles }
        #expect(zip(steps, steps.dropFirst()).allSatisfy { abs($0.x) > abs($1.x) }, "it closes with every booking")
        #expect(steps.last?.x == 0)
        #expect(steps.allSatisfy { $0.y == steps[0].y && $0.z == steps[0].z }, "and moves no other ring")
        // Almost done has to look different from done.
        #expect(abs(GyroAttitude(state(.planning, 0.93, 1, 1)).angles.x) > 0.1)
    }

    @Test func theMoodsAreDifferentStances() {
        let moods = Mood.allCases.map { GyroAttitude(state($0)) }
        for (index, one) in moods.enumerated() { for other in moods[(index + 1)...] { #expect(one != other) } }
        #expect(GyroAttitude(state(.aligned)).angles == .zero && GyroAttitude(state(.lost)).glow == 0)
        #expect(GyroAttitude(state(.lost)).light < GyroAttitude(state(.home)).light)
    }

    @Test func itComesToRestAndStopsThere() {
        for mood in Mood.allCases {
            var motion = GyroMotion(GyroAttitude(state(mood)))
            motion.scatter()
            var steps = 0
            while motion.step(1 / 60), steps < 1_200 { steps += 1 }
            #expect(steps < 600, "\(mood) still moves after ten seconds")
            #expect(motion == GyroMotion(GyroAttitude(state(mood))), "\(mood) rests somewhere else")
        }
    }

    @Test func aThrowRunsOnThenComesBack() {
        var motion = GyroMotion(GyroAttitude(state(.planning)))
        for step in 0..<12 {
            motion.hold([0, Float(step) * 0.08, 0])
            _ = motion.step(1 / 60)
        }
        let atRelease = motion.turn.y
        motion.release()
        for _ in 0..<12 { _ = motion.step(1 / 60) }
        #expect(motion.turn.y > atRelease + 0.1, "it stopped with the finger")
        var steps = 0
        while motion.step(1 / 60), steps < 1_200 { steps += 1 }
        #expect(motion.turn == .zero && steps < 600)
    }

    @Test func aDroppedFrameCannotThrowIt() {
        var motion = GyroMotion(GyroAttitude(state(.planning)))
        motion.nudge([0, 9, 0])
        for _ in 0..<40 {
            _ = motion.step(0.1)
            #expect(simd_length(motion.turn) < 12)
        }
    }
}

@MainActor
struct StageTests {
    private func setting(_ mood: Mood, still: Bool) -> GyroStage.Setting {
        .init(state: GyroState(mood: mood), finish: .graphite, diameter: 120, scale: 1, reducesMotion: still)
    }

    /// Runs the stage as a display would, faster than real time.
    private func run(_ stage: GyroStage, seconds: Double) async {
        var now = Date()
        for _ in 0..<Int(seconds * 20) where stage.isMoving {
            now += 0.05
            stage.tick(now)
            try? await Task.sleep(for: .milliseconds(6))
        }
    }

    @Test func nothingRunsAtRest() async {
        let stage = GyroStage()
        stage.show(setting(.idle, still: false), entrance: true)
        #expect(stage.isMoving)
        await run(stage, seconds: 30)
        #expect(!stage.isMoving && stage.picture != nil)
        // The picture it rests on is the sharp one.
        #expect(stage.picture?.width == Int(GyroStillRequest.side(for: 120).rounded()))
    }

    @Test func reducedMotionTakesOnePictureAndNeverTurns() async {
        let stage = GyroStage()
        stage.show(setting(.travelling, still: true), entrance: true)
        #expect(await eventually { stage.picture != nil })
        await run(stage, seconds: 1)
        #expect(!stage.isMoving)
        stage.tap(at: CGSize(width: 50, height: 0))
        #expect(!stage.isMoving, "a tap set it spinning")
    }
}

/// The instrument as pictures, measured instead of looked at.
struct PictureTests {
    private struct Pixels {
        let side: Int
        let bytes: [UInt8]

        init(_ image: CGImage) throws {
            side = image.width
            var bytes = [UInt8](repeating: 0, count: image.width * image.width * 4)
            let context = try #require(CGContext(data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                                 space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            self.bytes = bytes
        }

        /// Lightness from 0 to 1 at a point measured from the middle in widths of the instrument.
        func value(_ x: Double, _ y: Double) -> Double {
            let column = Int((0.5 + x * GyroStillRequest.fit / 2) * Double(side)), row = Int((0.5 + y * GyroStillRequest.fit / 2) * Double(side)), at = (row * side + column) * 4
            return (0.2126 * Double(bytes[at]) + 0.7152 * Double(bytes[at + 1]) + 0.0722 * Double(bytes[at + 2])) / 255
        }

        /// The brightest yellow anywhere: how much more red than blue there is.
        var yellow: Double { stride(from: 0, to: bytes.count, by: 4).map { Double(bytes[$0]) - Double(bytes[$0 + 2]) }.max().map { $0 / 255 } ?? 0 }
    }

    /// One plain ring, seen from this far off square.
    private func ring(_ finish: Finish, tilt: Float) async throws -> Pixels {
        let ring = Ring(outer: 1, inner: 0.8, halfThickness: 0.024, bevel: 0.007, scale: .plain)
        let pose = Pose(frame: GyroAttitude.turn(tilt, 0, 0), angles: [], globe: GyroAttitude.turn(0, 0, 0))
        let print = try #require(await GyroPress.take(Instrument(rings: [ring], globe: nil, finish: finish), pose, Shot(side: 400, fit: Float(GyroStillRequest.fit), looks: 4)))
        return try Pixels(print.image)
    }

    /// Turned metal shows the lamp as a band. Seen face on it once went one flat grey.
    @Test(arguments: [Finish.graphite, .bare], [Float(-16), -8, 0, 8, 16])
    func aRingFacingYouIsNeverOneFlatTone(finish: Finish, tilt: Float) async throws {
        let pixels = try await ring(finish, tilt: tilt), squash = Double(cos(tilt * .pi / 180))
        let round = stride(from: 0.0, to: 360, by: 6).map { pixels.value(0.9 * cos($0 * .pi / 180), 0.9 * squash * sin($0 * .pi / 180)) }
        let most = try #require(round.max()), least = try #require(round.min())
        #expect(most > least * 1.35, "from \(least) to \(most)")
        // In the dark the metal stays well under the arc, which is close to full.
        if finish == .graphite { #expect(most < 0.6, "\(most)") }
    }

    @Test func onlyTheNextFlightIsLit() async throws {
        func yellow(_ time: FixedTime, _ mood: Mood) async throws -> Double {
            var state = GyroState(mood: mood, trip: Stage.japan, now: time.now)
            state.nextTime = nil
            let image = try #require(await GyroPress.still(GyroStillRequest(state: state, finish: .graphite, diameter: 300, scale: 1)))
            return try Pixels(image).yellow
        }
        #expect(try await yellow(Stage.time, .planning) > 0.6)
        #expect(try await yellow(FixedTime(now: Day(2027, 2, 1).at(9, in: .gmt), zone: .gmt), .home) < 0.1)
    }

    /// At the size of an icon the dimmest mood has to stand out from its ground.
    @Test(arguments: Mood.allCases)
    func everyMoodCanBeSeenAtTheSizeOfAnIcon(mood: Mood) async throws {
        let image = try #require(await GyroPress.still(GyroStillRequest(state: GyroState(mood: mood), finish: .graphite, diameter: 28, scale: 3)))
        let pixels = try Pixels(image)
        let values = stride(from: -0.98, through: 0.98, by: 0.04).flatMap { x in stride(from: -0.98, through: 0.98, by: 0.04).map { pixels.value(x, $0) } }
        #expect(values.count { $0 > 0.16 } > 150, "\(mood): \(values.count { $0 > 0.16 })")
    }

    @Test func equalStillsAreKept() async throws {
        let request = GyroStillRequest(state: GyroState(mood: .aligned), finish: .bare, diameter: 41, scale: 2)
        #expect(GyroPress.kept(request) == nil)
        let first = await GyroPress.still(request), second = await GyroPress.still(request)
        #expect(first != nil && first === second)
    }
}
