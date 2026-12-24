import CoreText
import SwiftUI
import Testing
@testable import Pearl

@MainActor
@Suite("Design system")
struct DesignSystemTests {
    @Test("The font file registers under its PostScript name")
    func fontLoads() {
        FontBook.register()
        #expect(FontBook.isInstalled)
    }

    @Test("Figures share a width at every weight used, so amounts line up")
    func figureWidths() {
        FontBook.register()
        for weight in [400, 440, 560] as [CGFloat] {
            let cut = FontCut(size: 100, weight: weight)
            #expect(abs(FontBook.width(of: "111", in: cut) - FontBook.width(of: "888", in: cut)) < 0.5)
        }
    }

    @Test("A light animates through every one of its values")
    func lightVector() {
        for mood in PearlMood.allCases {
            var light = PearlMood.bright.light
            light.animatableData = mood.light.animatableData
            #expect(light == mood.light)
        }
    }

    @Test("Light and small pearls are drawn at their full size, in both appearances", arguments: [true, false])
    func pictures(isDark: Bool) throws {
        let horizon = try #require(HorizonPicture.make(isDark: isDark))
        #expect(horizon.width > 100 && horizon.height > 100)
    }

    @Test("The dial fills the circle and brings any category to the top the short way")
    func dial() throws {
        let ledger = SeedLedger.make(today: Fixture.today)
        let ring = DialRing(categories: CategoryStatus.all(in: ledger, month: Fixture.month).filter { $0.limit > .zero })
        let last = try #require(ring.segments.last)
        #expect(abs(last.end + DialRing.gap - 2 * .pi) < 0.0001)
        for segment in ring.segments {
            let turn = ring.turn(bringing: segment.id, from: 0.4)
            #expect(ring.category(under: turn) == segment.id)
            #expect(abs(turn - 0.4) <= .pi + 0.0001)
        }
    }

    @Test("Every icon's path data parses and stays on the 24-point grid", arguments: IconName.allCases)
    func icons(icon: IconName) throws {
        let path = try #require(SVGPath.parse(icon.data))
        #expect(CGRect(x: 1, y: 1, width: 22, height: 22).contains(path.boundingRect))
    }

    @Test("Category icons in the starter set exist")
    func starterIcons() {
        #expect(Category.starters.allSatisfy { IconName(rawValue: $0.symbol) != nil })
    }

    @Test("Relative and absolute commands draw the same shape")
    func relative() throws {
        let absolute = try #require(SVGPath.parse("M2 2L10 2V10H2Z M4 4C4 6 6 8 8 8S10 4 12 4Q14 4 14 6T16 8"))
        let relative = try #require(SVGPath.parse("m2 2 8 0v8h-8z m2 2c0 2 2 4 4 4s2-4 4-4q2 0 2 2t2 2"))
        #expect(absolute.description == relative.description)
    }

    @Test("Arcs land on their end point and bulge the right way")
    func arcs() throws {
        let half = try #require(SVGPath.parse("M0 10A10 10 0 0 1 20 10"))
        #expect(abs(half.boundingRect.minY) < 0.01)
        #expect(abs(half.boundingRect.width - 20) < 0.01)
        // Flags may be written without separators.
        #expect(SVGPath.parse("M0 10a10 10 0 0120 0")?.boundingRect.width == half.boundingRect.width)
    }

    @Test("Malformed data is refused", arguments: ["", "L4 4", "M4", "M4 4 X", "M0 0C1 1 2 2", "M0 0Z5"])
    func malformed(data: String) { #expect(SVGPath.parse(data) == nil) }
}
