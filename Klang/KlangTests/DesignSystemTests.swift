import SwiftUI
import Testing
@testable import Klang

struct PaletteTests {
    @Test(arguments: [Palette.graphite, .aluminium])
    func lettersCanBeRead(palette: Palette) {
        for ground in [palette.ground, palette.groundHigh, palette.groundLow, palette.raised] {
            #expect(palette.ink.contrast(against: ground) >= 7)
            #expect(palette.inkSoft.contrast(against: ground) >= 4.5)
        }
        #expect(palette.onAction.contrast(against: palette.action) >= 7)
    }
}

struct HeatTests {
    @Test func itOnlyEverGetsBrighter() {
        let levels = (0...50).map { step -> Double in
            let color = Heat.channels(Double(step) / 50)
            return color.red * 0.2126 + color.green * 0.7152 + color.blue * 0.0722
        }
        #expect(zip(levels, levels.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func levelsOutsideTheScaleStopAtItsEnds() {
        #expect(Heat.channels(-1) == Heat.channels(0))
        #expect(Heat.channels(2) == Heat.channels(1))
    }
}

struct SteelTests {
    @Test func theSideTowardsTheLightIsBrighter() {
        let lathe = Lathe(bands: [], center: .zero, radius: 100, studio: Studio(lightX: -0.5, lightY: -0.8))
        let towards = atan2(-0.8, -0.5)
        #expect(lathe.light(angle: towards, lean: 0.5, finish: .polished) > lathe.light(angle: towards + .pi / 2, lean: 0.5, finish: .polished))
    }

    @Test func aFlatPolishedFaceIsTheSameAllRound() {
        let lathe = Lathe(bands: [], center: .zero, radius: 100, studio: Studio())
        #expect(abs(lathe.light(angle: 0, lean: 0, finish: .polished) - lathe.light(angle: 2, lean: 0, finish: .polished)) < 0.4)
    }
}

struct RingShapeTests {
    private let size = CGSize(width: 200, height: 200)

    private func point(_ share: Double) -> CGPoint {
        CGPoint(x: 100 + cos(RingShape.angle(share)) * 80, y: 100 + sin(RingShape.angle(share)) * 80)
    }

    @Test(arguments: [0.02, 0.25, 0.5, 0.75, 0.98])
    func aTouchReadsTheScaleUnderIt(share: Double) throws {
        #expect(abs(try #require(RingShape.share(at: point(share), in: size)) - share) < 0.001)
    }

    @Test func theGapBelongsToTheNearerEnd() {
        #expect(RingShape.share(at: CGPoint(x: 90, y: 190), in: size) == 0)
        #expect(RingShape.share(at: CGPoint(x: 110, y: 190), in: size) == 1)
        #expect(RingShape.share(at: CGPoint(x: 100, y: 100), in: size) == nil)
    }
}

struct WheelFigureTests {
    @Test func decimalsAreSetApart() {
        #expect(WheelFigure("125").fraction == nil)
        #expect(WheelFigure("122.5").whole == "122")
        #expect(WheelFigure("122.5").fraction == ".5")
        #expect(WheelFigure("122,5").fraction == ",5")
    }
}

struct SVGPathTests {
    private func bounds(_ data: String) -> CGRect { SVGPath.path(from: data).boundingRect }

    @Test func absoluteAndRelativeAgree() {
        #expect(bounds("M2 3L10 3L10 9Z") == bounds("m2 3l8 0l0 6z"))
        #expect(bounds("M2 3H10V9") == CGRect(x: 2, y: 3, width: 8, height: 6))
    }

    @Test func implicitLinesAfterAMove() {
        #expect(bounds("M0 0 4 0 4 5") == CGRect(x: 0, y: 0, width: 4, height: 5))
    }

    @Test func arcsIncludingPackedFlags() {
        let circle = bounds("M12 4a8 8 0 1 1 -.01 0Z")
        #expect(abs(circle.width - 16) < 0.1 && abs(circle.height - 16) < 0.1)
        let packed = bounds("M0 5a5 5 0 0110 0")
        #expect(abs(packed.width - 10) < 0.01 && abs(packed.height - 5) < 0.01)
    }

    @Test func smoothCurvesReflect() {
        #expect(SVGPath.path(from: "M0 0C0 5 5 5 5 0S10 -5 10 0").currentPoint == CGPoint(x: 10, y: 0))
        #expect(SVGPath.path(from: "M0 0Q5 5 10 0T20 0").currentPoint == CGPoint(x: 20, y: 0))
    }

    @Test func rubbishEndsQuietly() {
        #expect(SVGPath.path(from: "").isEmpty)
        #expect(SVGPath.path(from: "M1 1L").currentPoint == CGPoint(x: 1, y: 1))
        #expect(SVGPath.path(from: "hello").isEmpty)
    }

    @Test(arguments: Icon.allCases)
    func iconsStayOnTheGrid(icon: Icon) {
        let box = bounds(icon.data)
        #expect(!box.isEmpty || box.width > 0 || box.height > 0)
        #expect(CGRect(x: 0, y: 0, width: 24, height: 24).contains(box))
    }
}

struct CoolingTests {
    @Test func theRingOnlyCoolsWhileYouRest() {
        let steps = (0...20).map { LiveRing.temperature(1 - Double($0) / 20) }
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 > $1 })
        // Nearly white when it is struck, still orange half way, bare steel at the end.
        #expect(steps[0] > 0.95 && (0.5...0.7).contains(steps[10]) && steps[20] == 0)
    }

    @Test func aPoseHalfWayIsHalfWay() {
        let (cold, hot) = (MassState.cold.pose, MassState.hot.pose)
        #expect(MassPose.between(cold, hot, share: 0) == cold)
        #expect(abs(MassPose.between(cold, hot, share: 0.5).heat - (cold.heat + hot.heat) / 2) < 0.0001)
    }

    @Test func warmingAndRestingCanBeToldApartWhenSmall() {
        let (warming, resting) = (MassState.warming.pose, MassState.resting.pose)
        // By how hot the core is and by how far it leans, since at 28 points nothing finer survives.
        #expect(warming.heat - resting.heat >= 0.15 && warming.leanY - resting.leanY >= 0.2)
    }
}
