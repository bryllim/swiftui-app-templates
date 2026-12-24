import Relief
import SwiftUI

/// The sand, the rings in it and the light on them. Everything here is a finished picture seen through a
/// mask, so nothing is worked out again while it moves.
struct SandStage: View {
    var scenes: SandScenes
    var phase: FocusPhase
    var running: Running?
    /// Rings to show when nothing is running.
    var rings: Double
    /// Whether the rings that showed the length are still on their way out.
    var isClearing: Bool
    /// 0 to 1 while the stone is held to end a session. The sand is smoothed as it goes.
    var hold: Double
    /// Which way the finger on the dial is, or `nil` when there is none.
    var fingerAngle: Double?
    var time: any TimeSource
    /// 0 before the last light has crossed the garden, 1 after.
    var crossing: Double

    @State private var crumble: CGImage?

    private var layout: StageLayout { scenes.layout }
    private var isMoving: Bool { phase == .working || phase == .paused }

    var body: some View {
        ZStack {
            Developed(picture: scenes.smooth)
            if phase == .resting {
                Ripples(scenes: scenes).transition(.opacity)
            }
            if isMoving, !isClearing, let running {
                Cutting(scenes: scenes, crumble: crumble, running: running, hold: hold, time: time)
            } else {
                Developed(picture: scenes.raked).mask { RakedDisc(scenes: scenes, crumble: crumble, count: rings) }
                if let fingerAngle {
                    Moonlight(scenes: scenes, ring: max(rings.rounded(.up) - 1, 0), head: fingerAngle)
                        .transition(.opacity)
                }
            }
            if phase == .finished { passingLight }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: scenes.crumble) { crumble = await PictureLibrary.shared.develop(scenes.crumble) }
    }

    /// One band of moonlight from corner to corner, seen only where there are rings.
    private var passingLight: some View {
        Developed(picture: scenes.lit)
            .mask { PassingBand(place: crossing) }
            .mask { RakedDisc(scenes: scenes, crumble: crumble, count: rings) }
    }
}

/// Everything already raked, as a mask. Its last ridge has slid back into the sand in places.
private struct RakedDisc: View {
    var scenes: SandScenes
    var crumble: CGImage?
    var count: Double

    var body: some View {
        ZStack {
            disc(max(count - 0.75, 0))
            disc(count).mask { Crumble(picture: crumble) }
        }
    }

    private func disc(_ count: Double) -> some View {
        Ring(outline: scenes.outline, centre: scenes.layout.centre, distance: count > 0 ? scenes.distance(ofRing: count) : 0).fill(.black)
    }
}

/// Until it has been worked out the ridge is simply whole.
private struct Crumble: View {
    var picture: CGImage?

    var body: some View {
        if let picture { Image(decorative: picture, scale: 1) } else { Color.black }
    }
}

/// The ring being cut now, inside the rings already done.
private struct Cutting: View {
    var scenes: SandScenes
    var crumble: CGImage?
    var running: Running
    var hold: Double
    var time: any TimeSource

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The head of the groove moves about a point in this long, which is as fine as it can be seen to move.
    static let beat = 1.0 / 12

    private var layout: StageLayout { scenes.layout }

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 5 : Self.beat, paused: running.isPaused || hold > 0)) { _ in
            let elapsed = running.elapsed(at: time.now)
            let done = (elapsed / 60).rounded(.down), part = elapsed / 60 - done
            ZStack {
                Rings(scenes: scenes, crumble: crumble, count: done * (1 - hold))
                Group {
                    Developed(picture: scenes.raked).mask {
                        ZStack {
                            RidgeMask(scenes: scenes, ring: done, widths: [(0.6, 1)]).equatable()
                            RidgeMask(scenes: scenes, ring: done, widths: [(1, 1)]).equatable().mask { Crumble(picture: crumble) }
                        }
                        .mask { Swept(layout: layout, part: part) }
                    }
                    ZStack {
                        // For the first part of a lap the light reaches back past the top, and that much of it
                        // is still on the ring just finished.
                        let isNewLap = part * 360 < Moonlight.tail
                        Moonlight(scenes: scenes, ring: done, head: part * 360)
                            .mask {
                                HStack(spacing: 0) {
                                    Color.black.opacity(isNewLap ? 0 : 1)
                                    RightHalf(layout: layout)
                                }
                            }
                        if isNewLap, done > 0 {
                            Moonlight(scenes: scenes, ring: done - 1, head: part * 360)
                                .mask { HStack(spacing: 0) { Color.black; Color.clear } }
                        }
                    }
                        .opacity(running.isPaused ? 0 : 1)
                        .animation(Motion.weather, value: running.isPaused)
                }
                .opacity(hold > 0 ? 0 : 1)
                .animation(Motion.settle, value: hold > 0)
            }
        }
    }
}

// The masks below are each drawn once and then only turned, by the graphics hardware. Drawing a gradient
// afresh for every step of the rake took ten times the work of everything else on the screen.

/// The part of a lap already raked, from the top round to the head.
private struct Swept: View {
    var layout: StageLayout
    var part: Double

    var body: some View {
        let head = Turning(layout: layout, degrees: part * 360) { HalfTurn() }
        HStack(spacing: 0) {
            // The second half of the lap is on the left, and shows nothing until the head gets there.
            Color.black.opacity(part > 0.5 ? 1 : 0)
            RightHalf(layout: layout).overlay { Color.black.opacity(max(part - 0.6, 0) * 2.5) }
        }
        .mask {
            ZStack {
                head
                HStack(spacing: 0) {
                    Color.clear
                    Color.black.opacity(part > 0.5 ? 1 : 0)
                }
            }
        }
    }
}

/// The right half of the screen. Above the stone it is let in gently along its edge, so that a lap does not
/// begin with a clean cut. Below the stone the two halves must meet, so there the edge is sharp.
private struct RightHalf: View {
    var layout: StageLayout

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 7)
                Color.black
            }
            .frame(height: layout.centre.y)
            Color.black
        }
    }
}

/// Everything up to half a lap behind the head, with loose sand pushed a little way ahead of it.
private struct HalfTurn: View {
    var body: some View {
        AngularGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.499), .init(color: .black, location: 0.5),
                                .init(color: .black, location: 0.992), .init(color: .clear, location: 1)], center: .center, angle: .degrees(-90))
    }
}

/// Turns a square drawing about the stone, big enough that its corners never come into view.
private struct Turning<Content: View>: View {
    var layout: StageLayout
    var degrees: Double
    @ViewBuilder var content: Content

    var body: some View {
        let side = layout.size.height * 1.5
        content
            .frame(width: side, height: side)
            .rotationEffect(.degrees(degrees))
            .position(layout.centre)
    }
}

/// One ridge as a mask, drawn again only when the rake moves out to the next.
private struct RidgeMask: View, Equatable {
    var scenes: SandScenes
    var ring: Double
    /// Lines laid over each other: how wide, in ridges, and how strong.
    var widths: [(CGFloat, Double)]

    nonisolated static func == (a: RidgeMask, b: RidgeMask) -> Bool { a.ring == b.ring && a.scenes == b.scenes }

    var body: some View {
        let layout = scenes.layout
        let line = Ring(outline: scenes.outline, centre: layout.centre, distance: scenes.distance(ofRing: ring + 0.5))
        ZStack {
            ForEach(widths.indices, id: \.self) { index in
                line.stroke(.black.opacity(widths[index].1), style: StrokeStyle(lineWidth: scenes.spacing * widths[index].0))
            }
        }
    }
}

/// The rings already cut. A view of its own, so that it is left alone until the count changes.
private struct Rings: View {
    var scenes: SandScenes
    var crumble: CGImage?
    var count: Double

    var body: some View {
        Developed(picture: scenes.raked).mask { RakedDisc(scenes: scenes, crumble: crumble, count: count) }
    }
}

/// Moonlight on one ridge, brightest at its head and gone a little way behind it. It is the moonlit
/// picture seen through a thin arc, so the light falls on real grains and spills onto the ridges beside.
struct Moonlight: View {
    var scenes: SandScenes
    var ring: Double
    /// Degrees clockwise from the top.
    var head: Double

    /// How many degrees behind the head it reaches.
    static let tail = 110.0
    /// How many degrees it takes to die away ahead of the rake.
    private static let lead = 5.0

    /// What the light falls on: the ridge itself, a little of its neighbours, and a trace of the sand beyond.
    /// On pale sand it takes in the grooves on both sides as well, which are what make it look bright.
    private var spill: [(CGFloat, Double)] {
        // Fine grooves are too thin to carry the light alone.
        let wide = max(6 / scenes.spacing, 1)
        return scenes.isDark ? [(7 * wide, 0.06), (2.6 * wide, 0.18), (0.62 * wide.squareRoot(), 1)] : [(1.5 * wide.squareRoot(), 1)]
    }

    var body: some View {
        ZStack {
            // Pale sand round a bright ridge catches some of what comes off it.
            if !scenes.isDark { Color.white.mask { ridge([(6, 0.16), (4, 0.24), (2.4, 0.34)]) } }
            Developed(picture: scenes.lit).mask { ridge(spill) }
        }
    }

    private func ridge(_ widths: [(CGFloat, Double)]) -> some View {
        RidgeMask(scenes: scenes, ring: ring, widths: widths).equatable()
            .mask { Turning(layout: scenes.layout, degrees: head + Self.lead * 0.5) { Comet() } }
    }

    private struct Comet: View {
        var body: some View {
            let tip = Moonlight.lead / 360, length = Moonlight.tail / 360
            let stops = (0...10).map { step in
                let share = Double(step) / 10
                return Gradient.Stop(color: .black.opacity(pow(share, 1.7)), location: 1 - tip - (1 - share) * length)
            }
            AngularGradient(stops: [.init(color: .clear, location: 0)] + stops + [.init(color: .clear, location: 1)], center: .center, angle: .degrees(-90))
        }
    }
}

/// A soft band across the whole screen at an angle, square to the light.
private struct PassingBand: View, Animatable {
    var place: Double

    nonisolated var animatableData: Double {
        get { place }
        set { place = newValue }
    }

    var body: some View {
        let at = -0.45 + place * 1.9
        LinearGradient(stops: [.init(color: .clear, location: at - 0.42), .init(color: .black.opacity(0.85), location: at),
                               .init(color: .clear, location: at + 0.20)],
                       startPoint: UnitPoint(x: 0, y: 0.05), endPoint: UnitPoint(x: 1, y: 0.62))
    }
}

/// A break: long waves that come and go very slowly over smooth sand.
private struct Ripples: View {
    var scenes: SandScenes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let period = 26.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: reduceMotion)) { timeline in
            let share = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.period) / Self.period
            Developed(picture: scenes.rippled).mask {
                LinearGradient(stops: Self.swell(reduceMotion ? 0.25 : share), startPoint: .top, endPoint: .bottom)
            }
        }
    }

    /// Two swells on their way down the screen, joined end to end so that they never start over.
    private static func swell(_ share: Double) -> [Gradient.Stop] {
        (0...16).map { step in
            let place = Double(step) / 16
            let wave = 0.5 + 0.5 * cos((place * 1.4 - share) * 2 * .pi)
            return .init(color: .black.opacity(0.12 + 0.88 * wave * wave), location: place)
        }
    }
}
