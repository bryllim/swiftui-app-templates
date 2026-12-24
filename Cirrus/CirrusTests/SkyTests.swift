import Foundation
import SwiftUI
import Testing
@testable import Cirrus
@testable import SkyEngine

/// The renderer. Clouds are made at the sketch size, which runs the same recipe as the full one in a fraction of the time.
struct SkyTests {
    /// The graphics chip and the processor each have the recipe written out. They have to make the same cloud.
    @Test(arguments: CloudKind.allCases)
    func chipAndProcessorAgree(_ kind: CloudKind) async throws {
        guard let press = await CloudPress() else { return }
        let chip = try await press.make(kind, finish: .quick, evolved: 0), processor = CloudPlate.make(kind, finish: .quick)
        #expect(chip.width == processor.width && chip.height == processor.height && chip.isLit == processor.isLit)
        let pixels = chip.width * chip.height
        for plane in 0..<CloudPlate.planes(isLit: chip.isLit) {
            var sum = 0, far = 0
            for i in 0..<pixels {
                let gap = abs(Int(chip.map(plane)[i]) - Int(processor.map(plane)[i]))
                sum += gap
                if gap > 12 { far += 1 }
            }
            #expect(Double(sum) / Double(pixels) < 1, "map \(plane) differs by \(Double(sum) / Double(pixels)) of 255 on average")
            #expect(Double(far) / Double(pixels) < 0.01, "\(far) pixels of map \(plane) are far off")
        }
    }

    @Test func theChipIsReallyUsed() async { #expect(await CloudPress() != nil, "every simulator and phone that runs this app has one") }

    @Test func cloudsSurviveTheDisk() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Clouds-\(UUID().uuidString)"), store = PlateStore(folder: folder)
        let plate = CloudPlate.make(.fair, finish: .quick)
        #expect(!store.has(.fair, evolved: false))
        store.save(plate, evolved: false)
        let back = try #require(store.load(.fair, evolved: false))
        #expect(back.data == plate.data)
        try Data("rubbish".utf8).write(to: folder.appending(path: "fair-a-\(PlateStore.edition).cloud"))
        #expect(store.load(.fair, evolved: false) == nil)
    }

    /// A cloud that cannot be read back is simply made again, and written over the damaged one.
    @Test func aDamagedCloudIsMadeAgain() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Clouds-\(UUID().uuidString)"), file = folder.appending(path: "fair-a-\(PlateStore.edition).cloud")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("rubbish".utf8).write(to: file)
        let store = PlateStore(folder: folder), studio = SkyStudio(store: store)
        #expect(await studio.plate(for: .fair).width > 0)
        for _ in 0..<600 where store.load(.fair, evolved: false) == nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(store.load(.fair, evolved: false)?.width == CloudPlate.Finish.full.width)
    }

    @Test func aMinuteNeverChangesTheSkyMuch() throws {
        // From before dawn until after it, where the light changes fastest.
        let start = try instant("2026-06-21T03:30:00Z"), clear = Conditions.made(.some)
        var last: Pixels?
        for minute in 0...180 {
            let moment = SkyDirector.moment(at: start.addingTimeInterval(Double(minute) * 60), place: SamplePlaces.lisbon, conditions: clear)
            let sky = SkyPainter(light: Daylight(moment)).paint()
            if let last {
                var jumped = 0
                let looked = stride(from: 0, to: sky.count, by: 4 * 7)
                for i in looked where (0..<3).contains(where: { abs(Int(sky[i + $0]) - Int(last[i + $0])) > 8 }) { jumped += 1 }
                // Only right beside the rising sun may it change by more than a few steps of 256.
                let share = Double(jumped) / Double(sky.count / 28)
                #expect(share < 0.02, "\(share) of the sky jumps at minute \(minute)")
            }
            last = sky
        }
    }

    @Test func aStripOfSkyIsTheSizeAskedFor() async throws {
        let studio = SkyStudio(store: PlateStore(folder: nil)), moment = SkyDirector.moment(at: try instant("2026-06-21T12:00:00Z"), place: SamplePlaces.lisbon, conditions: .made(.broken))
        let strip = try #require(await studio.strip(moment, size: CGSize(width: 393, height: 152), isSnow: false))
        #expect(strip.image.width == 393 && strip.image.height == 152)
        let range = strip.shade.range(in: CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(range.upperBound > range.lowerBound)
    }

    @Test func aStormGoesDarkAndAnEmptySkyHasOnlyWisps() throws {
        let noon = try instant("2026-06-21T12:00:00Z")
        let storm = SkyDirector.moment(at: noon, place: SamplePlaces.lisbon, conditions: .made(.storm)), clear = SkyDirector.moment(at: noon, place: SamplePlaces.lisbon, conditions: .made(.clear))
        #expect(storm.gloom > 0.6 && storm.clouds.map(\.kind) == [.storm])
        #expect(clear.gloom == 0 && clear.clouds.map(\.kind) == [.wisps])
    }
}

/// Words have to stand out from the sky by 4.5 to 1 whatever the hour and the weather.
struct ContrastTests {
    private static let window = CGSize(width: 393, height: 852)

    private func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    /// Laying a filter over a colour mixes the stored values, not the light. Black lies over the top of the window, and deep
    /// water, which gives off a little light of its own, over the foot.
    private func filtered(_ light: Float, _ filter: Double, isWater: Bool) -> Double {
        let stored = light <= 0.0031308 ? Double(light) * 12.92 : 1.055 * pow(Double(light), 1 / 2.4) - 0.055
        let water = isWater ? [0.05, 0.10, 0.19] : [0, 0, 0], c = water.map { linear(stored * (1 - filter) + $0 * filter) }
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
    }

    @Test(arguments: StagedWeather.allCases.filter { $0 != .turning })
    func wordsCanBeReadUnderEverySky(_ weather: StagedWeather) async throws {
        let studio = SkyStudio(store: PlateStore(folder: nil)), midnight = try instant("2026-06-20T23:00:00Z")
        let top = Areas.status + [Areas.header, Areas.icons, CGRect(x: 0, y: 0.12, width: 0.5, height: 0.15), CGRect(x: 0, y: 0.27, width: 0.86, height: 0.07)]
        for hour in stride(from: 0.0, to: 24, by: 1.5) {
            let moment = SkyDirector.moment(at: midnight.addingTimeInterval(hour * 3600), place: SamplePlaces.lisbon, conditions: weather.conditions(hoursFromNow: 0))
            let shade = await studio.frame(moment, window: Self.window, resting: false).shade
            for (areas, isWater) in [(top, false), (Areas.ruler(), true)] {
                let range = shade.range(in: areas), ink = Ink(over: range, current: nil, onWater: isWater)
                let contrast = ink.isLight ? 1.05 / (filtered(range.upperBound, ink.filter, isWater: isWater) + 0.05) : (Double(range.lowerBound) + 0.05) / (0.0056 + 0.05)
                #expect(contrast >= Ink.contrast, "\(weather) at \(hour): \(contrast)")
            }
            // Behind a sheet the clock is always white, over the same sky with a filter and a scrim on it.
            let sky = shade.range(in: Areas.status).upperBound, filter = Ink(over: shade.range(in: top), current: nil).filter
            for scheme in [ColorScheme.light, .dark] {
                let covered = 1.05 / (filtered(sky, 1 - (1 - filter) * (1 - Ink.scrim(scheme)), isWater: false) + 0.05)
                #expect(covered >= Ink.contrast, "\(weather) at \(hour) behind a \(scheme) sheet: \(covered)")
            }
        }
    }

    @Test func inkDoesNotFlickerAtTheBorder() {
        let ground: ClosedRange<Float> = 0.235...0.262
        let fromLight = Ink(over: ground, current: Ink(isLight: true)), fromDark = Ink(over: ground, current: Ink(isLight: false))
        #expect(fromLight.isLight || !fromDark.isLight)
    }

    @Test func quietWordsOnTheDetailPageCanBeRead() {
        for step in 0...20 {
            let sky = Float(step) / 20, depth = Ink.depth(over: sky)
            // Deep water over the brightest sky there is, then white words at less than full strength over that.
            let stored = pow(Double(sky), 1 / 2.2), deep = [0.05, 0.10, 0.19]
            let ground = deep.map { stored * (1 - depth) + $0 * depth }, word = ground.map { $0 * (1 - Ink.quiet) + Ink.quiet }
            func light(_ c: [Double]) -> Double { 0.2126 * linear(c[0]) + 0.7152 * linear(c[1]) + 0.0722 * linear(c[2]) }
            #expect((light(word) + 0.05) / (light(ground) + 0.05) >= Ink.contrast, "over \(sky)")
        }
    }
}
