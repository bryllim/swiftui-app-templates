import SwiftUI
import Testing
@testable import Basalt

struct SVGPathTests {
    @Test func readsAbsoluteAndRelativeCommands() {
        #expect(SVGPath.path("M0 0 H10 V10 H0 Z").boundingRect == CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(SVGPath.path("m1,1 h10v10h-10z").boundingRect == CGRect(x: 1, y: 1, width: 10, height: 10))
        #expect(SVGPath.path("M0 0 10 0 10 10").currentPoint == CGPoint(x: 10, y: 10))
    }

    @Test func splitsNumbersThatRunTogether() {
        #expect(SVGPath.path("M1.5.5L-3-4").currentPoint == CGPoint(x: -3, y: -4))
        #expect(SVGPath.path("M0 0L1e1 2").currentPoint == CGPoint(x: 10, y: 2))
        // Arc flags may touch each other and the next number.
        let end = SVGPath.path("M0 5A5 5 0 0110 5").currentPoint ?? .zero
        #expect(hypot(end.x - 10, end.y - 5) < 0.001)
    }

    @Test func arcsBulgeTheRightWay() {
        let over = SVGPath.path("M0 5 A5 5 0 0 1 10 5").boundingRect
        #expect(abs(over.minY) < 0.01 && abs(over.maxY - 5) < 0.01)
        let under = SVGPath.path("M0 5 A5 5 0 0 0 10 5").boundingRect
        #expect(abs(under.minY - 5) < 0.01 && abs(under.maxY - 10) < 0.01)
        let large = SVGPath.path("M0 5 A10 10 0 1 1 10 5").boundingRect
        #expect(large.height > 15)
    }

    @Test func smoothCurvesReflectTheLastControlPoint() {
        let shorthand = SVGPath.path("M0 0 C0 5 5 5 5 0 S10 -5 10 0")
        let explicit = SVGPath.path("M0 0 C0 5 5 5 5 0 C5 -5 10 -5 10 0")
        #expect(shorthand.description == explicit.description)
    }

    @Test func badDataStopsQuietly() {
        #expect(SVGPath.path("M0 0 L10 10 L oops").currentPoint == CGPoint(x: 10, y: 10))
        #expect(SVGPath.path("").isEmpty)
        #expect(SVGPath.path("10 10").isEmpty)
    }

    @Test(arguments: Icon.allCases)
    func iconsFillTheirGrid(icon: Icon) {
        let bounds = icon.path.boundingRect
        #expect(!icon.path.isEmpty)
        #expect(CGRect(x: 2, y: 2, width: 20, height: 20).insetBy(dx: -0.6, dy: -0.6).contains(bounds))
        #expect(max(bounds.width, bounds.height) >= 11)
    }
}
