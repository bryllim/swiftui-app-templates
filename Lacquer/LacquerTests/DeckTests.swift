import Foundation
import Testing
@testable import Lacquer

/// Where the needle is, and what that means.
struct DeckTests {
    private let plan = SidePlan(lengths: [("a", 150), ("b", 90), ("c", 200)])

    @Test func anglesAndDistancesAgreeBothWays() {
        let arm = Tonearm.standard
        for radius in stride(from: 0.3, through: 1.0, by: 0.01) {
            #expect(abs(arm.radius(at: arm.angle(at: radius)) - radius) < 1e-9)
        }
        #expect(arm.angle(at: 0.9) > arm.angle(at: 0.5), "further out is a wider angle")
        #expect(arm.radius(at: arm.parked) > 1, "it waits clear of the record")
    }

    @Test func aPointUnderTheNeedleGivesTheAngleBack() {
        let deck = StageLayout(size: CGSize(width: 393, height: 852), top: 59, bottom: 34).deck
        for radius in stride(from: 0.44, through: 0.95, by: 0.03) {
            let angle = deck.arm.angle(at: radius), needle = deck.needle(angle)
            #expect(abs(deck.armAngle(towards: needle) - angle) < 1e-6)
            #expect(abs(hypot(needle.x - deck.centre.x, needle.y - deck.centre.y) / deck.radius - radius) < 1e-6)
        }
    }

    @Test func everyMomentHasItsOwnPlace() {
        for (track, length) in [("a", 150.0), ("b", 90), ("c", 200)] {
            for seconds in stride(from: 0.5, to: length, by: 7) {
                let found = plan.place(at: plan.radius(of: .init(track: track, seconds: seconds)))
                #expect(found?.track == track && abs((found?.seconds ?? 0) - seconds) < 0.001)
            }
        }
    }

    @Test func theNeedleOnlyEverMovesInwards() {
        var last = 1.0
        for (track, length) in [("a", 150.0), ("b", 90), ("c", 200)] {
            for seconds in stride(from: 0.0, through: length, by: 5) {
                let radius = plan.radius(of: .init(track: track, seconds: seconds))
                #expect(radius < last && radius >= SidePlan.innermost - 1e-9)
                last = radius
            }
        }
    }

    @Test func gapsAndEdgesGoToTheNearestMusic() {
        let a = plan.bands[0], b = plan.bands[1]
        #expect(plan.place(at: (a.inner + b.outer) / 2) == .init(track: "b", seconds: 0))
        #expect(plan.place(at: 2) == .init(track: "a", seconds: 0))
        #expect(plan.place(at: 0) == .init(track: "c", seconds: 200))
        #expect(SidePlan(lengths: []).place(at: 0.6) == nil)
    }

    @Test func everySideOfEveryRecordFits() {
        for album in Catalogue.albums {
            #expect(!album.sideA.isEmpty && !album.sideB.isEmpty)
            for side in Side.allCases {
                let bands = SidePlan(album.tracks(on: side)).bands
                #expect((bands.last?.inner ?? 0) >= SidePlan.innermost - 1e-9)
                for (first, second) in zip(bands, bands.dropFirst()) { #expect(first.inner > second.outer) }
            }
        }
    }

    @Test @MainActor func theArmTravelsUpAndComesDownOnItsMark() {
        let motion = DeckMotion(), start = Date(timeIntervalSince1970: 0)
        let away = DeckMotion.Aim(spin: 200, arm: 0.9, isUp: true, light: 1), on = DeckMotion.Aim(spin: 200, arm: 0.6, isUp: false, light: 1)
        motion.step(to: start, aim: away)
        var highest = 0.0, lowest = 1.0
        for frame in 1...300 {
            motion.step(to: start + Double(frame) / 60, aim: on)
            highest = max(highest, motion.lift)
            lowest = min(lowest, motion.arm ?? 0)
        }
        #expect(abs((motion.arm ?? 0) - 0.6) < 0.001 && motion.lift < 0.02)
        #expect(lowest > 0.597, "it does not swing past")
        #expect(motion.velocity == 200)
    }
}
