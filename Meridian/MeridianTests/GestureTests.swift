import SwiftUI
import Testing
import UIKit
import UIKit.UIGestureRecognizerSubclass
@testable import Meridian

/// Picking things up, swiping rows, and telling either from a tap.
@MainActor
struct GestureTests {
    private let content = PlanContent(trip: Stage.japan, now: Stage.time.now)
    private let place = Stage.japan.item(SampleTrips.placeID)!

    /// The gesture is made once. What it calls was drawn before anything moved, and once knew only of no minutes at all.
    @Test func whatIsPutDownIsSavedByClosuresFromBeforeTheMove() async throws {
        let desk = Stage.desk(), model = PlanViewModel(desk: desk), carry = PlanCarry()
        await model.load()
        let content = try #require(model.state.value), item = place
        var steps: [PlanCarry.Step] = [], shown = 0, moved: (item: TripItem, minutes: Int)?
        let tracker = LiftTracker { touch in
            if let step = carry.drag(item, by: touch.distance, in: content) { steps.append(step) }
            shown = carry.minutes
        } ended: { touch in moved = carry.putDown(at: touch.map { Double($0.distance) }, in: content) }
        tracker.handle(.began, at: 400)
        for y in stride(from: 402.0, through: 440, by: 2) { tracker.handle(.changed, at: y) }
        tracker.handle(.ended, at: 440)
        let landed = try #require(moved, "it went back to where it was")
        #expect(landed.minutes == shown && landed.minutes > 0)
        #expect(steps.first == .lifted && steps.count { $0 == .ticked } >= 3)
        #expect(carry.item == nil && carry.minutes == 0)
        await model.move(landed.item, byMinutes: landed.minutes)
        #expect(try await desk.repository.logbook().trip(SampleTrips.japanID)?.item(item.id) == item.moved(byMinutes: landed.minutes))
    }

    /// The last thing the finger does may be to move, with no word of it until it is lifted.
    @Test func theLastStretchBeforeItIsPutDownCounts() {
        let carry = PlanCarry()
        carry.drag(place, by: 0, in: content)
        #expect(carry.putDown(at: 60, in: content)?.minutes == content.minutes(moving: place, by: 60))
    }

    @Test func aTouchThatIsTakenAwayMovesNothing() {
        let carry = PlanCarry()
        var wasMoved = false
        let tracker = LiftTracker { [place, content] in carry.drag(place, by: $0.distance, in: content) } ended: { [content] touch in
            wasMoved = carry.putDown(at: touch.map { Double($0.distance) }, in: content) != nil
        }
        tracker.handle(.began, at: 100)
        tracker.handle(.changed, at: 180)
        tracker.handle(.cancelled, at: 180)
        #expect(!wasMoved && carry.item == nil)
    }

    @Test func thePageRunningUnderItCarriesItToo() {
        let carry = PlanCarry()
        carry.drag(place, by: 0, in: content)
        carry.drag(place, by: 50, in: content)
        carry.scroll(by: 300, in: content)
        #expect(carry.distance == 350 && carry.minutes == content.minutes(moving: place, by: 350))
        #expect(carry.putDown(at: 50, in: content)?.minutes == content.minutes(moving: place, by: 350))
    }

    // MARK: Where it lands

    /// Folded hours give whole steps, and only a day's own name brings a thing back to the time it had.
    @Test func itLandsOnATimeWorthHaving() throws {
        for item in Stage.japan.items {
            let row = try #require(content.layout.entries.first { $0.id == "item-\(item.id)" })
            for distance in stride(from: -300.0, through: 300, by: 3) where abs(distance) >= 3 {
                let moved = item.moved(byMinutes: content.minutes(moving: item, by: distance)).start
                #expect(moved.minuteOfDay % 5 == 0 || moved.minuteOfDay == item.start.minuteOfDay)
                let there = row.top + distance
                guard item.kind != .stay, let entry = content.layout.entries.last(where: { $0.top <= there && there < $0.bottom }) else { continue }
                switch entry.kind {
                case .day(let day, _):
                    #expect(moved.day == day && moved.minuteOfDay == item.start.minuteOfDay, "on the name of a day it goes to that day")
                case .idle(let hours) where hours > 4 && there + 1 < entry.bottom:
                    #expect(moved.minuteOfDay % 15 == 0, "\(moved.minuteOfDay) in \(hours) folded hours")
                    #expect(moved.date != item.start.date, "\(item.title) by \(distance) went back")
                default: break
                }
            }
        }
    }

    @Test func theFurtherItIsCarriedTheLaterItIs() {
        // Up to the name of the next day, where it takes the time it had.
        var last = 0
        for distance in stride(from: 0.0, through: 200, by: 4) {
            let next = content.minutes(moving: place, by: distance)
            guard next < 12 * 60 else { break }
            #expect(next >= last)
            last = next
        }
        #expect(last > 0)
    }

    // MARK: The page's edges

    @Test func thePageRunsOnlyUnderAFingerAtItsEdge() {
        #expect(EdgePull.speed(at: 400, top: 180, bottom: 750) == 0)
        #expect(EdgePull.speed(at: 185, top: 180, bottom: 750) < -400 && EdgePull.speed(at: 745, top: 180, bottom: 750) > 400)
        #expect(EdgePull.speed(at: 675, top: 180, bottom: 750) < 20, "it starts gently")
        #expect(EdgePull.speed(at: 2_000, top: 180, bottom: 750) == EdgePull.fastest)
        #expect(EdgePull.speed(at: 100, top: 90, bottom: 200) == 0, "too short to have edges")
    }

    // MARK: Rows that swipe

    @Test func aRowOpensAndClosesWhereTheFingerWasGoing() {
        var slide = RowSlide()
        slide.drag(-40, reveal: 150)
        #expect(slide.offset == -40 && !slide.isOpen, "it is not open until it is let go")
        slide.letGo(-60, reveal: 150)
        #expect(slide.offset == 0)
        slide.drag(-90, reveal: 150)
        slide.letGo(-90, reveal: 150)
        #expect(slide.offset == -150 && slide.isOpen)
        // Taken up again it goes on from where it stands.
        slide.drag(10, reveal: 150)
        #expect(slide.offset == -140)
        slide.letGo(120, reveal: 150)
        #expect(slide == RowSlide())
        slide.drag(300, reveal: 150)
        #expect(slide.offset == 0, "there is nothing on the other side")
        slide.close()
        slide.drag(-140, reveal: 150)
        slide.letGo(-20, reveal: 150)
        #expect(slide == RowSlide(), "flicked back")
    }

    @Test func aFingerThatWentSidewaysHasNotTapped() async throws {
        let trail = TouchTrail()
        trail.began(at: .zero)
        trail.moved(to: CGPoint(x: 6, y: 90))
        #expect(!trail.isSideways)
        trail.moved(to: CGPoint(x: -40, y: 2))
        trail.moved(to: .zero)
        #expect(trail.isSideways, "coming back does not make it a tap")
        trail.ended()
        #expect(trail.isSideways, "the button has yet to have its turn")
        #expect(await eventually { !trail.isSideways })
        trail.moved(to: CGPoint(x: 90, y: 0))
        #expect(!trail.isSideways)
    }
}

/// A finger that is wherever the test puts it.
private final class StagedTouch: UITouch {
    var place = CGPoint.zero
    override func location(in view: UIView?) -> CGPoint { place }
}

extension GestureTests {
    @Test func theSensorFollowsTheFirstFingerAndTakesNothing() async {
        let follower = TouchSensor.Follower(target: nil, action: nil), first = StagedTouch(), second = StagedTouch(), event = UIEvent()
        #expect(!follower.cancelsTouchesInView && !follower.delaysTouchesEnded && !follower.delaysTouchesBegan)
        #expect(!follower.canPrevent(UITapGestureRecognizer()) && !follower.canBePrevented(by: UIPanGestureRecognizer()))
        func isTapped() -> Bool {
            var isTapped = false
            TouchTrail.shared.tap { isTapped = true }
            return isTapped
        }
        first.place = CGPoint(x: 300, y: 400)
        follower.touchesBegan([first], with: event)
        #expect(isTapped())
        second.place = CGPoint(x: 20, y: 400)
        follower.touchesBegan([second], with: event)
        follower.touchesMoved([second], with: event)
        #expect(isTapped(), "a second finger is not a swipe")
        first.place.x = 240
        follower.touchesMoved([first], with: event)
        follower.touchesEnded([first], with: event)
        #expect(!isTapped(), "a button acts after the finger has gone")
        #expect(await eventually { isTapped() })
    }
}

extension AccessibilityTests {
    /// Being told to press is not being touched, whatever the last finger did.
    @Test func voiceOverAlwaysPresses() async throws {
        let (app, hosted) = try Shown.open(.pack, MockTripRepository(Stage.samples))
        defer { hosted.close() }
        #expect(await eventually { hosted.button("Change Book") != nil })
        TouchTrail.shared.began(at: .zero)
        TouchTrail.shared.moved(to: CGPoint(x: 80, y: 0))
        defer { TouchTrail.shared.ended() }
        try await hosted.press("Change Book")
        #expect(await eventually { app.root.sheets.count == 1 })
    }

    @Test func thePageScrollsUnderAFingerAtItsFoot() async throws {
        let scroller = PageScroller()
        let hosted = try Hosted(ScrollView { Color.clear.frame(height: 3_000).background { PageFinder(scroller: scroller) } })
        defer { hosted.close() }
        #expect(await eventually { scroller.page != nil && !hosted.pages.isEmpty })
        let page = try #require(hosted.pages.first), start = page.contentOffset.y
        var carried: CGFloat = 0
        scroller.pull(at: 840, foot: 0) { carried += $0 }
        #expect(await eventually { page.contentOffset.y > start + 60 })
        scroller.pull(at: 400, foot: 0) { carried += $0 }
        let rest = page.contentOffset.y
        #expect(abs(carried - (rest - start)) < 0.5, "carried \(carried), scrolled \(rest - start)")
        try await Task.sleep(for: .milliseconds(120))
        #expect(page.contentOffset.y == rest, "it goes on by itself")
        scroller.stop()
    }
}
