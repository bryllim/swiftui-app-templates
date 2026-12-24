import Foundation
import SwiftUI
import Testing
@testable import Vellum

@Suite("Light and glass") @MainActor
struct LightTests {
    @Test("Standing on a mood is purely that mood, and blends always sum to one")
    func blending() {
        for mood in Mood.allCases {
            #expect(MoodBlend(at: mood.place) == MoodBlend(mood))
            #expect(MoodBlend(at: mood.place).nearest == mood)
        }
        #expect(abs(MoodBlend(at: MapPoint(x: 0.5, y: 0.5)).shares.reduce(0, +) - 1) < 1e-9)
    }

    @Test("The glass fits the space it's given, whatever the mood", arguments: Mood.allCases)
    func bounds(mood: Mood) {
        let form = GlassForm(blend: MoodBlend(mood))
        for step in 0..<72 {
            let reach = form.reach(Double(step) / 72 * 2 * .pi)
            // The glass is drawn at 0.30 of its space, so 1.55 is where it would touch the side.
            #expect(reach > 0.5 && reach < 1.55)
        }
    }

    @Test("Opposite moods mix to a clean colour, no duller or darker than the pair", arguments: [false, true])
    func cleanMiddle(isDark: Bool) {
        let ends = [Mood.bright, .restless].map { MoodLight(MoodBlend($0), isDark: isDark).near }
        let middle = MoodLight(MoodBlend(shares: Mood.allCases.map { $0 == .bright || $0 == .restless ? 0.5 : 0 }), isDark: isDark).near
        #expect(middle.chroma > 0.65 * min(ends[0].chroma, ends[1].chroma))
        #expect(middle.lab.x >= (ends[0].lab.x + ends[1].lab.x) / 2)
    }

    @Test("Differences too small to see share a picture, and real ones don't")
    func recipes() {
        func recipe(_ angle: Double, _ mood: Mood = .calm, side: Int = 90) -> GlassRecipe {
            GlassRecipe(form: GlassForm(blend: MoodBlend(mood)), blend: MoodBlend(mood), lightAngle: angle, place: .init(x: 0.5, y: 0.5), isDark: false, side: side)
        }
        #expect(recipe(1) == recipe(1.001))
        #expect(recipe(1) != recipe(1.2) && recipe(1) != recipe(1, .low))
        #expect(recipe(1).limited(to: 40) == recipe(1, side: 40) && recipe(1).limited(to: 400) == recipe(1))
    }

    @Test("Glass is drawn once and kept")
    func kiln() async throws {
        let kiln = GlassKiln()
        let recipe = GlassRecipe(form: GlassForm(), blend: MoodBlend(.calm), lightAngle: 1, place: .init(x: 0.5, y: 0.5), isDark: true, side: 60)
        #expect(kiln.ready(recipe) == nil)
        let first = try #require(await kiln.picture(recipe))
        #expect(first.body.width == 60 && kiln.ready(recipe)?.body === first.body)
    }

    @Test("Bundled fonts really load")
    func fonts() { #expect(Typeface.missing().isEmpty) }
}

@Suite("One finger or two") @MainActor
struct FingersTests {
    private func taps(_ fingers: Fingers) -> Bool {
        var isTapped = false
        fingers.tap { isTapped = true }
        return isTapped
    }

    @Test("A pinch never taps, whichever finger lifts last, and the next touch does")
    func pinch() {
        let fingers = Fingers()
        fingers.began(down: 1)
        #expect(taps(fingers))
        fingers.began(down: 2)
        #expect(!taps(fingers))
        fingers.lifted(down: 1)
        #expect(!taps(fingers))
        fingers.lifted(down: 0)
        #expect(!taps(fingers))
        fingers.began(down: 1)
        #expect(taps(fingers))
    }

    @Test("VoiceOver can press buttons soon after a pinch")
    func forgets() async {
        let fingers = Fingers()
        fingers.began(down: 2)
        fingers.lifted(down: 0)
        #expect(await eventually { taps(fingers) })
    }
}

@Suite("The pile")
struct PileTests {
    private let path = SheetPath(top: 115, height: 874, band: 130)

    @Test("Sheets never change order, and stay on screen")
    func order() {
        let places = stride(from: -600.0, through: 2000, by: 130).map { path.stand(at: $0, room: 130).y }
        #expect(zip(places, places.dropFirst()).allSatisfy { $0 < $1 })
        #expect((places.last ?? 0) < 874)
    }

    @Test("Between the two ends a sheet is exactly where scrolling puts it")
    func middle() {
        #expect(path.stand(at: 300, room: 130) == SheetPath.Stand(y: 300, scale: 1, opacity: 1))
        #expect(path.legibility(at: 300, room: 130).words == 1)
    }

    @Test("Words are gone before the next sheet lies over them")
    func covered() {
        #expect(path.legibility(at: 40, room: 130).words == 0)
        #expect(path.legibility(at: 1200, room: 130).date == 0)
    }
}

@Suite("SVG path parser")
struct SVGPathTests {
    @Test("Absolute, relative and shorthand commands draw the same square")
    func squares() {
        let absolute = SVGPath.parse("M2 2 L10 2 L10 10 L2 10 Z").boundingRect
        #expect(absolute == CGRect(x: 2, y: 2, width: 8, height: 8))
        #expect(SVGPath.parse("m2,2h8v8h-8z").boundingRect == absolute)
        #expect(SVGPath.parse("M2 2 10 2 10 10 2 10z").boundingRect == absolute)
    }

    @Test("Run-together numbers and arc flags are split properly")
    func compactNumbers() {
        #expect(SVGPath.parse("M0 0L.5.5-1-1").boundingRect == CGRect(x: -1, y: -1, width: 1.5, height: 1.5))
        let circle = SVGPath.parse("M0 5a5 5 0 1110 0a5 5 0 11-10 0").boundingRect
        #expect(abs(circle.width - 10) < 0.05 && abs(circle.height - 10) < 0.05)
    }

    @Test("Broken data keeps what came before it")
    func malformed() {
        #expect(SVGPath.parse("M0 0 L4 0 L oops").boundingRect.width == 4)
        #expect(SVGPath.parse("").isEmpty)
    }

    @Test("Every icon parses and stays on its grid", arguments: Glyph.allCases)
    func icons(glyph: Glyph) {
        let box = SVGPath.parse(glyph.rawValue).boundingRect
        #expect(box.width > 4 && box.minX >= 2 && box.maxX <= 22 && box.minY >= 2 && box.maxY <= 22)
    }
}
