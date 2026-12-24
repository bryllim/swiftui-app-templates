import SkyEngine
import SwiftUI
import Testing
import UIKit
@testable import Cirrus

extension OnScreen {
    /// The clock and the signal, as the phone itself says it is drawing them.
    @MainActor
    @Suite(.serialized)
    struct StatusBarTests {
        private func open(_ app: AppEnvironment, phone: UIUserInterfaceStyle) throws -> (UIWindow, () -> UIStatusBarStyle?) {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.overrideUserInterfaceStyle = phone
            window.rootViewController = UIHostingController(rootView: RootView(app: app).coloursStatusBar())
            window.makeKeyAndVisible()
            return (window, { scene.statusBarManager?.statusBarStyle })
        }

        private func close(_ window: UIWindow) {
            window.isHidden = true
            window.rootViewController = nil
        }

        private func stage(_ state: StagedState = .loaded, screen: StagedScreen = .home, weather: StagedWeather, hour: Double = 12) -> AppEnvironment {
            // Midsummer's day in Lisbon, from its midnight.
            let app = LaunchOptions.stage(state, screen: screen, weather: weather, time: FixedTime(now: Date(timeIntervalSince1970: 1_781_996_400 + hour * 3600)), plates: PlateStore(folder: nil))
            LaunchOptions.route(app, to: screen, query: "")
            return app
        }

        /// What the words at the top are drawn in, worked out from the same sky.
        private func ink(_ app: AppEnvironment) -> Bool? {
            app.sky.frame.map { Ink(over: $0.shade.range(in: Areas.status + [Areas.header, Areas.icons]), current: nil).isLight }
        }

        /// The clear window over the app must never be the one that is typed into, touched or read out.
        @Test func theCoverStaysOutOfTheWay() async throws {
            // The app that hosts these tests has a cover of its own.
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            #expect(await eventually { covers(scene).count == 1 })
            let own = try #require(covers(scene).first)
            let (window, _) = try open(stage(weather: .fog), phone: .light)
            #expect(await eventually { covers(scene).count == 2 })
            let cover = try #require(covers(scene).first { $0 !== own })
            #expect(!cover.isKeyWindow && !cover.isUserInteractionEnabled && cover.accessibilityElementsHidden)
            #expect(cover.hitTest(CGPoint(x: 100, y: 300), with: nil) == nil)
            close(window)
            #expect(await eventually { covers(scene).count == 1 }, "it goes when the page does")
        }

        private func covers(_ scene: UIWindowScene) -> [UIWindow] {
            scene.windows.filter { $0.windowLevel == .normal + 1 && !$0.isHidden }
        }

        @Test(arguments: [UIUserInterfaceStyle.light, .dark], [StagedWeather.clear, .storm, .snow, .fog])
        func followsTheSkyAndNotThePhone(_ phone: UIUserInterfaceStyle, _ weather: StagedWeather) async throws {
            var seen: Set<Bool> = []
            for hour in [1.0, 6.5, 12, 15, 20.7] {
                let app = stage(weather: weather, hour: hour), (window, style) = try open(app, phone: phone)
                defer { close(window) }
                #expect(await eventually { app.sky.frame?.isFinal == true })
                let isLight = try #require(ink(app) as Bool?)
                seen.insert(isLight)
                #expect(await eventually { style() == (isLight ? .lightContent : .darkContent) }, "\(weather) at \(hour): \(String(describing: style()))")
            }
            if weather == .fog { #expect(seen == [true, false], "fog is pale by day and dark by night") }
            if weather == .storm || weather == .clear { #expect(seen == [true]) }
        }

        @Test(arguments: [UIUserInterfaceStyle.light, .dark])
        func turnsAsTimeIsDraggedAndUnderWhateverIsOpened(_ phone: UIUserInterfaceStyle) async throws {
            let app = stage(weather: .fog), (window, style) = try open(app, phone: phone)
            defer { close(window) }
            #expect(await eventually { style() == .darkContent }, "pale fog at noon")
            app.home.travel(to: app.home.now.addingTimeInterval(13 * 3600))
            #expect(await eventually { style() == .lightContent }, "one in the morning")
            app.home.returnToNow()
            #expect(await eventually { style() == .darkContent }, "noon again")

            app.router.showsPlaces = true
            #expect(await eventually { style() == .lightContent }, "places")
            app.router.sheet = .search
            try await Task.sleep(for: .seconds(1))
            #expect(style() == .lightContent, "a sheet over places")
            app.router.sheet = nil
            app.router.showsPlaces = false
            #expect(await eventually { style() == .darkContent }, "home again")

            app.router.sheet = .settings
            #expect(await eventually { style() == .lightContent }, "a sheet")
            app.router.sheet = nil
            #expect(await eventually { style() == .darkContent }, "and without it")
        }

        @Test(arguments: [UIUserInterfaceStyle.light, .dark])
        func isWhiteOverTheDetail(_ phone: UIUserInterfaceStyle) async throws {
            let app = stage(screen: .detail, weather: .fog), (window, style) = try open(app, phone: phone)
            defer { close(window) }
            #expect(await eventually { (Self.page(in: window)?.contentOffset.y ?? 0) > 400 })
            #expect(await eventually { style() == .lightContent })
            let page = try #require(Self.page(in: window))
            #expect(await eventually {
                // The scroll that opened the app on the detail may still have a frame to go, and would undo this one.
                if page.contentOffset.y != 0 { page.setContentOffset(.zero, animated: false) }
                return style() == .darkContent
            }, "back at the top")
        }

        /// The page of the home screen, which is the only thing there that scrolls up and down.
        private static func page(in view: UIView) -> UIScrollView? {
            (view as? UIScrollView) ?? view.subviews.lazy.compactMap(page).first
        }

        /// Lets go of the page the way a finger does, through the scroll view's own delegate.
        @Test func thePageNeverRestsPartWay() async throws {
            let app = stage(weather: .broken), (window, _) = try open(app, phone: .dark)
            defer { close(window) }
            #expect(await eventually { app.sky.frame != nil && (Self.page(in: window)?.contentSize.height ?? 0) > window.bounds.height * 2 })
            let page = try #require(Self.page(in: window)), detail = window.bounds.height
            func rests(from start: CGFloat, at offset: CGFloat, speed: CGFloat, heading target: CGFloat) -> CGFloat {
                page.setContentOffset(CGPoint(x: 0, y: start), animated: false)
                page.delegate?.scrollViewWillBeginDragging?(page)
                page.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
                var end = CGPoint(x: 0, y: target)
                page.delegate?.scrollViewWillEndDragging?(page, withVelocity: CGPoint(x: 0, y: speed), targetContentOffset: &end)
                return end.y
            }
            #expect(abs(rests(from: 0, at: 200, speed: 0.6, heading: detail - 330) - detail) < 1, "a swipe up")
            #expect(abs(rests(from: 0, at: 300, speed: 3, heading: detail + 900) - detail) < 1, "a hard flick")
            #expect(abs(rests(from: 0, at: 60, speed: 0, heading: 60)) < 1, "a nudge")
            #expect(abs(rests(from: detail, at: detail - 200, speed: -0.6, heading: detail - 420)) < 1, "back down")
            #expect(abs(rests(from: detail + 100, at: detail + 300, speed: 0.5, heading: detail + 500) - detail - 500) < 1, "free inside the detail")
        }

        @Test func aWindowTallerThanTheScreenCanBeReadToItsEnd() {
            #expect(PageRest.rest(300, from: 0, view: 667, detail: 1000) == 300)
            #expect(PageRest.rest(340, from: 300, view: 667, detail: 1000) == 333)
            #expect(PageRest.rest(600, from: 300, view: 667, detail: 1000) == 1000)
            #expect(PageRest.rest(900, from: 1400, view: 667, detail: 1000) == 1000)
            #expect(PageRest.rest(500, from: 1400, view: 667, detail: 1000) == 333)
            #expect(PageRest.rest(80, from: 0, view: 852, detail: 0) == 80, "before anything has been measured")
        }
    }
}
