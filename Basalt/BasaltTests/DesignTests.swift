import Relief
import SwiftUI
import Testing
import UIKit
@testable import Basalt

struct DesignTests {
    /// Quiet text is translucent, so it is measured as it lands on each ground.
    @Test(arguments: [Palette.dark, .light])
    func textIsReadable(palette: Palette) {
        for ground in [palette.ground, palette.groundLit, palette.raised] {
            for text in [palette.text, palette.textQuiet] { #expect(text.over(ground).contrast(against: ground) >= 4.5) }
            #expect(palette.mark.over(ground).contrast(against: ground) >= 3)
        }
        #expect(palette.onFill.contrast(against: palette.fill) >= 4.5)
    }

    @Test func timesAndLengthsReadPlainly() {
        #expect(Wording.countdown(183) == "3:03")
        #expect(Wording.countdown(1_499.2) == "25:00")
        #expect(Wording.countdown(5_400) == "90:00")
        #expect(Wording.duration(125) == "2\u{A0}h 5\u{A0}min")
        #expect(Wording.spokenDuration(61) == "1 hour 1 minute")
        let english = Locale(identifier: "en_GB")
        #expect(Wording.day(Stage.today - 1, today: Stage.today, locale: english) == "Yesterday")
        #expect(Wording.day(Stage.today - 3, today: Stage.today, locale: english) == "Monday")
        #expect(Wording.gap(from: Stage.today - 3, to: Stage.today - 2, locale: english).contains(" and "))
    }

    @Test func aStoneIsReadOutWhole() {
        let stone = GardenStone(session: Stage.session(minutes: 10, note: "Phone rang"), project: Stage.thesis)
        let words = Wording.stone(stone, timeZone: Stage.zone)
        #expect(words.hasPrefix("Thesis, 10 minutes, at 9:00"))
        #expect(words.hasSuffix("ended early, Phone rang"))
    }
}

/// The rule that matters most at home: no ring ever runs behind words.
struct StageLayoutTests {
    static let phones = [CGSize(width: 375, height: 667), CGSize(width: 375, height: 812), CGSize(width: 393, height: 852), CGSize(width: 440, height: 956)]

    @Test(arguments: phones, [StageText(), StageText(header: 118, line: 66, foot: 72, headerReach: 250)])
    func ringsKeepClearOfTheTimeAndTheTopLines(size: CGSize, text: StageText) {
        let hasButton = size.height < 700
        let layout = StageLayout(size: size, safeTop: hasButton ? 20 : 59, safeBottom: hasButton ? 0 : 34, text: text)
        #expect(layout.stone > 30)
        for minutes in MinuteDial.range {
            let outer = layout.stone + SandScene.Plot.margin + CGFloat(minutes) * layout.spacing(forMinutes: minutes)
            #expect(layout.centre.y + outer < layout.timeCentre - layout.timeReach, "\(minutes) minutes")
            let corner = hypot(max(layout.centre.x - text.headerReach, 0), layout.centre.y - layout.safeTop - 8 - text.header)
            #expect(outer < corner, "\(minutes) minutes")
        }
    }

    @Test func aLongerSessionIsRakedFiner() {
        let layout = StageLayout(size: CGSize(width: 393, height: 852), safeTop: 59, safeBottom: 34)
        let spacings = [10, 25, 45, 60, 90].map(layout.spacing(forMinutes:))
        #expect(spacings[0] == spacings[1])
        #expect(zip(spacings.dropFirst(), spacings.dropFirst(2)).allSatisfy { $0 > $1 })
        #expect(spacings[4] >= 1.2, "finer than this it is no longer a groove")
    }

    @Test func theDialCrossesTheTopWithoutJumping() {
        var dial = MinuteDial(minutes: 25)
        dial.turn(to: 354)
        dial.turn(to: 6)
        dial.release()
        #expect(dial.minutes == 26)
        dial.turn(to: 0)
        for angle in stride(from: 0.0, through: 360 * 12, by: 40) { dial.turn(to: angle.truncatingRemainder(dividingBy: 360)) }
        #expect(dial.minutes == 90)
    }
}

struct GardenLayoutTests {
    private func layout(_ lengths: [Double], width: CGFloat = 375) -> GardenLayout {
        let sessions = lengths.enumerated().map { Stage.session(hour: 7 + $0.offset, minutes: $0.element, planned: $0.element) }
        let strip = Stretch.strip(Ledger(sessions: sessions, timeZone: Stage.zone), projects: [Stage.thesis], today: Stage.today)
        return GardenLayout(strip, width: width, label: { _ in CGSize(width: 172, height: 78) }, quiet: 80, today: Stage.today, emptyToday: 240)
    }

    @Test(arguments: [[25], [25, 25, 25, 50], [90, 90, 90], [5, 5, 5, 5, 5, 5, 5, 5, 5, 5], [90, 5, 45, 15, 60, 25, 25]] as [[Double]])
    func stonesStayOnTheSandAndOffEachOther(lengths: [Double]) throws {
        let plot = try #require(layout(lengths).plots.first)
        #expect(plot.places.count == lengths.count)
        for (index, place) in plot.places.enumerated() {
            #expect(place.centre.x - place.reach >= 0 && place.centre.x + place.reach <= 375)
            #expect(place.centre.y + place.reach <= plot.height)
            #expect(place.centre.x - place.reach >= 172 || place.centre.y - place.reach >= 77, "it lies on the date")
            for other in plot.places.prefix(index) {
                let apart = hypot(place.centre.x - other.centre.x, place.centre.y - other.centre.y)
                #expect(apart >= (place.reach + other.reach) * 0.88)
            }
        }
    }

    /// A date that is wider than its room runs across the rings beside it.
    @Test(arguments: ["en_US", "en_GB", "de_DE", "fr_FR", "pt_BR", "fil_PH", "ru_RU", "ja_JP", "ko_KR"])
    func everyDateFitsTheRoomItIsGiven(locale: String) {
        let size = TextStyle.title.spec.size, font = UIFont.systemFont(ofSize: size)
        for back in 0..<400 {
            let date = Wording.day(Stage.today - back, today: Stage.today, locale: Locale(identifier: locale))
            let real = (date as NSString).size(withAttributes: [.font: font]).width
            #expect(real <= GardenLayout.width(ofDate: date, size: size), "\(date)")
        }
    }

    @Test func sizeGoesByTime() {
        let short = GardenLayout.radius(minutes: 25), long = GardenLayout.radius(minutes: 50)
        #expect(abs((long * long) / (short * short) - 2) < 0.01)
        #expect(GardenLayout.rings(minutes: 25) == 5 && GardenLayout.rings(minutes: 50) == 10 && GardenLayout.rings(minutes: 1) == 1)
    }

    /// Pictures of past days are kept, so nothing done today may move them.
    @Test func aNewStoneMovesNothingBeforeIt() throws {
        func top(_ sessions: [Session]) -> [GardenLayout.Plot] {
            let strip = Stretch.strip(Ledger(sessions: sessions, timeZone: Stage.zone), projects: [Stage.thesis], today: Stage.today)
            return GardenLayout(strip, width: 393, label: { _ in CGSize(width: 172, height: 78) }, quiet: 80, today: Stage.today, emptyToday: 240).plots
        }
        let old = [Stage.session(daysAgo: 4), Stage.session(daysAgo: 1)]
        #expect(top(old).dropLast() == top(old + [Stage.session()]).dropLast())
    }
}

struct FurrowTests {
    private let furrows = SandScene.Furrows(base: 200, heights: [40, 40, 160, 90, 40], left: 20, right: 220, lines: 15)

    @Test func theFieldPassesThroughEveryHourAndNeverAboveTheHighest() {
        for (index, height) in furrows.heights.enumerated() { #expect(abs(furrows.height(at: 20 + CGFloat(index) * 50) - height) < 0.01) }
        for x in stride(from: CGFloat(0), through: 240, by: 1) { #expect((39.9...160.1).contains(furrows.height(at: x))) }
        #expect(furrows.height(at: 0) == 40 && furrows.height(at: 240) == 40)
    }
}

@MainActor
struct AppIconTests {
    @Test(arguments: [true, false])
    func itIsOpaqueAndFullSize(isDark: Bool) throws {
        let image = try #require(AppIconArtwork.png(isDark: isDark).flatMap(UIImage.init(data:))?.cgImage)
        #expect(image.width == 1024 && image.height == 1024)
        #expect([.none, .noneSkipLast, .noneSkipFirst].contains(image.alphaInfo))
    }

    @Test func theSoundIsInTheApp() {
        #expect(Bundle.main.url(forResource: Chime.file, withExtension: nil) != nil)
    }
}
