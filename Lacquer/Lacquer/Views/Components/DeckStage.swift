import SwiftUI

/// The record on the deck, from a rim along the bottom of the screen to the whole player, as one object that moves.
struct DeckStage: View, Animatable {
    enum Origin {
        /// Along the bottom of the screen, where the last record was put away.
        case rim
        /// The shelf, where it was pulled from.
        case shelf
        /// Out of sight, because another record's rim is still on its way out.
        case below
    }

    var player: PlayerViewModel
    var look: RecordLook
    var layout: StageLayout
    /// 0 is put away, 1 is the player.
    var lift: Double
    var origin = Origin.rim
    /// How far it has been pushed aside.
    var slide: CGFloat = 0
    /// Where the shelf let go of it.
    var pull: CGFloat = 0
    var motion: DeckMotion

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Off when nothing is moving, so a record at rest costs nothing.
    @State private var isAwake = true

    nonisolated var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(lift, slide) }
        set { (lift, slide) = (newValue.first, newValue.second) }
    }

    private var place: (centre: CGPoint, radius: CGFloat) {
        let end = layout.deck
        guard origin == .shelf else {
            var centre = layout.centre(lift: lift)
            if origin == .below { centre.y += (layout.peek + 30) * (1 - lift) }
            return (centre, end.radius)
        }
        let start = CGPoint(x: layout.facing.x, y: layout.facing.y + pull)
        return (CGPoint(x: start.x + (end.centre.x - start.x) * lift, y: start.y + (end.centre.y - start.y) * lift),
                layout.shelfRadius + (end.radius - layout.shelfRadius) * lift)
    }

    private var aim: DeckMotion.Aim {
        let arm = Tonearm.standard, isOn = [.playing, .waiting].contains(player.phase) && (player.isPlaying || player.seconds > 0.05 || player.aim != nil)
        return DeckMotion.Aim(spin: player.isHeld ? nil : player.isPlaying && player.aim == nil && !reduceMotion ? Speed.degreesPerSecond * player.speed.rate : 0,
                              arm: isOn ? arm.angle(at: player.needleRadius) : arm.parked,
                              isUp: isOn && (!player.isPlaying || player.aim != nil || player.isHeld),
                              light: player.phase == .finished ? 0.16 : player.isPlaying ? 1 : 0.78)
    }

    var body: some View {
        let aim = aim, (centre, radius) = place, geometry = DeckGeometry(centre: CGPoint(x: centre.x + slide, y: centre.y), radius: radius)
        let shown = max(0, min((lift - 0.55) / 0.4, 1))
        ZStack {
            RecordPool(look: look, radius: radius, drawnRadius: layout.deckRadius, strength: 0.2 + 0.8 * lift)
                .position(x: geometry.centre.x + radius * RecordPool.offset.width, y: geometry.centre.y + radius * RecordPool.offset.height)
            TimelineView(.animation(paused: !isAwake)) { timeline in
                let _ = motion.step(to: timeline.date, aim: aim, isInstant: reduceMotion)
                ZStack {
                    RecordDisc(look: look, radius: radius, drawnRadius: layout.deckRadius, angle: motion.angle, light: motion.light)
                        .position(geometry.centre)
                    if shown > 0 {
                        TonearmView(length: layout.deck.length, heading: layout.deck.heading(motion.arm ?? aim.arm), lift: motion.lift, presence: shown)
                            .position(x: layout.deck.pivot.x + (1 - shown) * 40, y: layout.deck.pivot.y - (1 - shown) * 30)
                    }
                }
                .onChange(of: timeline.date) { if motion.isResting(at: aim) { isAwake = false } }
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .onChange(of: aim) { isAwake = true }
        .allowsHitTesting(false)
    }
}

/// The record that was on the deck, on its way out while another takes its place: down behind the edge of the screen if it
/// was only a rim, or off to the left if the player is open.
struct LeavingRecord: View, Animatable {
    var look: RecordLook
    var layout: StageLayout
    var isOpen: Bool
    var angle: Double
    /// 0 is where it was, 1 is gone.
    var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let from = layout.centre(lift: isOpen ? 1 : 0)
        RecordDisc(look: look, radius: layout.deckRadius, angle: angle, light: 1 - progress * 0.5)
            .position(x: from.x - (isOpen ? layout.size.width * 1.3 * progress : 0), y: from.y + (isOpen ? 0 : (layout.peek + 30) * progress))
            .frame(width: layout.size.width, height: layout.size.height)
            .allowsHitTesting(false)
    }
}
