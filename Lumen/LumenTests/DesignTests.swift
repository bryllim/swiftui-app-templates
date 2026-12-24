import SwiftUI
import Testing
import UIKit
@testable import Lumen

struct DesignTests {
    @Test(arguments: Typeface.allCases)
    func fontsAreReallyLoaded(face: Typeface) {
        #expect(face.isAvailable)
        #expect(UIFont(name: face.postScriptName, size: 12)?.fontName == face.postScriptName)
    }

    /// The same words must get wider as the weight axis moves, or the axis is being ignored.
    @Test func theWeightAxisIsUsed() {
        func width(_ weight: CGFloat) -> CGFloat {
            let font = Typeface.figtree.font(size: 40, weight: weight)
            return NSAttributedString(string: "Thursday", attributes: [.font: font]).size().width
        }
        #expect(width(800) > width(300) * 1.05)
    }

    /// Quiet text is translucent, so it is measured as it lands on each ground, from an
    /// unlit room to a fully lit one.
    @Test(arguments: [Palette.dark, .light], [0.0, 0.5, 1])
    func textIsReadable(palette: Palette, brightness: Double) {
        let lit = [0.0, 0.5, 1].flatMap { warmth in
            let light = palette.light(brightness: brightness, warmth: warmth)
            return [light.pool, light.edge]
        }
        for ground in lit + [palette.ground, palette.pool, palette.raised] {
            for text in [palette.text, palette.textQuiet] {
                #expect(text.over(ground).contrast(against: ground) >= 4.5)
            }
            #expect(palette.outline.over(ground).contrast(against: ground) >= 3)
        }
        #expect(palette.onFill.contrast(against: palette.fill) >= 4.5)
    }

    @Test func morningIsCoolAndEveningIsWarm() {
        func warmth(_ part: DayPart) -> Double {
            let glow = Palette.dark.temperature(part.warmth).glow
            return glow.red - glow.blue
        }
        #expect(warmth(.morning) < 0)
        #expect(zip(DayPart.allCases, DayPart.allCases.dropFirst()).allSatisfy { warmth($0) < warmth($1) })
    }

    /// Every light is gold in a pale room, so the time of day has to survive as a shade of it.
    @Test func morningIsPalerThanEveningInDaylight() {
        func depth(_ part: DayPart) -> Double {
            let face = Palette.light.temperature(part.warmth).face
            return face.red - face.blue
        }
        #expect(zip(DayPart.allCases, DayPart.allCases.dropFirst()).allSatisfy { depth($0) + 0.05 < depth($1) })
    }

    @Test func theDarkRoomStaysBlackWhenEverythingIsDone() {
        let light = Palette.dark.light(brightness: 1, warmth: 1)
        #expect(light.edge == Palette.dark.ground)
        #expect(light.pool.red < 0.12 && light.pool.red - light.pool.blue < 0.02)
    }

    @Test func pigmentsMixAndClamp() {
        let black = Pigment(0x000000), white = Pigment(0xFFFFFF)
        #expect(black.mixed(with: white, by: 0.5).red == 0.5)
        #expect(black.mixed(with: white, by: 7) == white)
        #expect(abs(white.contrast(against: black) - 21) < 0.01)
    }
}

struct RowSlotsTests {
    @Test func evenRowsSwapHalfway() {
        let slots = RowSlots(heights: [60, 60, 60, 60])
        #expect(slots.destination(of: 0, draggedTo: 29) == 0)
        #expect(slots.destination(of: 0, draggedTo: 31) == 1)
        #expect(slots.destination(of: 2, draggedTo: -500) == 0)
        #expect(slots.destination(of: 1, draggedTo: 9_000) == 3)
    }

    /// Dragging slowly through rows of mixed heights must move one way only, and must
    /// give the same answer once the row has moved as it did before.
    @Test(arguments: 0..<5)
    func unevenRowsNeverFlicker(start: Int) {
        let original: [CGFloat] = [60, 180, 84, 240, 60]
        #expect(RowSlots(heights: original).destination(of: start, draggedTo: RowSlots(heights: original).top(of: start)) == start)
        var heights = original
        var index = start
        var last = 0
        for top in stride(from: -20.0, through: 700, by: 1) {
            let target = RowSlots(heights: heights).destination(of: index, draggedTo: top)
            heights.insert(heights.remove(at: index), at: target)
            index = target
            #expect(RowSlots(heights: heights).destination(of: index, draggedTo: top) == index)
            #expect(index >= last)
            last = index
        }
        #expect(last == 4)
    }
}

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

@MainActor
struct AppIconTests {
    @Test func exportsAnOpaqueFullSizeIcon() throws {
        let image = try #require(AppIconArtwork.png().flatMap(UIImage.init(data:))?.cgImage)
        #expect(image.width == 1024 && image.height == 1024)
        #expect([.none, .noneSkipLast, .noneSkipFirst].contains(image.alphaInfo))
    }
}
