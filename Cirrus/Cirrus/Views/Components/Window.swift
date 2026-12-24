import SkyEngine
import SwiftUI

/// The inks that work over the sky as it is now.
struct Inks: Equatable {
    var above: Ink
    var below: Ink
    /// How much deep water has to lie over this sky before white words can be read anywhere on it.
    var depth: Double
}

/// The whole screen, edge to edge, and how much of it the clock and the home bar take.
struct Pane: Equatable {
    var size: CGSize
    var insets: EdgeInsets
}

/// How far the page has been pulled up, and how often the cloud has been touched. Kept apart from every other state, so
/// that scrolling redraws only the few things that move with it.
@MainActor
@Observable
final class PageMotion {
    var offset: CGFloat = 0
    private(set) var touches = 0

    func touch() { touches += 1 }
}

/// The sky behind a screen at one instant, and the inks its words should use. Its content fills the screen, edges and all.
struct Window<Content: View>: View {
    var date: Date
    var place: Place
    var conditions: Conditions
    /// Where the words are, in shares of the screen: those at the top and those at the bottom.
    var above: [CGRect]
    var below: [CGRect]
    /// How much lower than usual the cloud hangs, in shares of the screen's height.
    var drop: CGFloat = 0
    /// Size of the cloud next to the one that fills the window.
    var scale: CGFloat = 1
    var motion: PageMotion?
    @ViewBuilder var content: (_ inks: Inks, _ pane: Pane) -> Content

    @Environment(SkyConductor.self) private var conductor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var inks: Inks?

    /// Fog is not a cloud that hangs somewhere. It fills the window and stays there, or the dark sea would show under it.
    private var lowered: CGFloat { conditions.fog > 0.5 ? 0 : drop }

    var body: some View {
        GeometryReader { geometry in
            let edges = geometry.safeAreaInsets
            let window = CGSize(width: geometry.size.width + edges.leading + edges.trailing, height: geometry.size.height + edges.top + edges.bottom)
            let moment = SkyDirector.moment(at: date, place: place, conditions: conditions)
            ZStack {
                HangingSky(frame: conductor.frame, extras: extras, drop: lowered * window.height, motion: motion)
                filter
                if let inks {
                    content(inks, Pane(size: window, insets: edges))
                }
            }
            .frame(width: window.width, height: window.height)
            .ignoresSafeArea()
            .onChange(of: moment, initial: true) { conductor.show(moment, window: window, drop: lowered) }
            .onChange(of: window) { conductor.show(moment, window: window, drop: lowered) }
            .onChange(of: lowered) { conductor.show(moment, window: window, drop: lowered) }
        }
        .background(Color("LaunchSky").ignoresSafeArea())
        .preference(key: StatusInk.self, value: inks?.above.isLight)
        .onChange(of: conductor.frame?.shade, initial: true) { measure() }
        .onChange(of: above) { measure() }
        .onChange(of: below) { measure() }
    }

    private func measure() {
        guard let shade = conductor.frame?.shade else { return }
        let whole = shade.range(in: CGRect(x: 0, y: 0, width: 1, height: 1)).upperBound
        let next = Inks(above: Ink(over: shade.range(in: Areas.status + above), current: inks?.above), below: Ink(over: shade.range(in: below), current: inks?.below, onWater: true), depth: Ink.depth(over: whole))
        guard next != inks else { return }
        // The filter follows the light exactly; only a change of ink is eased.
        let turns = inks.map { next.above.isLight != $0.above.isLight || next.below.isLight != $0.below.isLight } ?? false
        withAnimation(turns ? Motion.words : nil) { inks = next }
    }

    private var extras: SkyLayers.Extras {
        SkyLayers.Extras(moonPhase: Celestial.moonPhase(at: date), isSnow: conditions.fall == .snow,
                         starTurn: Celestial.starTurn(at: date, longitude: place.longitude) * (place.latitude < 0 ? -1 : 1), isStill: reduceMotion, words: above.dropFirst().reduce(above.first ?? .zero) { $0.union($1) }, scale: scale)
    }

    /// A graduated filter, dark at the top and clear by the middle, only as strong as the words need.
    private var filter: some View {
        let end = above.map(\.maxY).max() ?? 0
        return LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: end), .init(color: .clear, location: min(end + 0.28, 1))], startPoint: .top, endPoint: .bottom)
            .opacity(inks?.above.filter ?? 0)
            .allowsHitTesting(false)
    }
}

/// The only part of the window that has to know how far the page is pulled up.
private struct HangingSky: View {
    var frame: SkyFrame?
    var extras: SkyLayers.Extras
    var drop: CGFloat
    var motion: PageMotion?

    var body: some View { SkyView(frame: frame, extras: extras, hang: drop - max(motion?.offset ?? 0, 0), touches: motion?.touches ?? 0) }
}

/// Deep water under the words at the foot of a screen. It begins at nothing, with no corner the eye would see as a line.
struct Ground: View {
    /// Where it starts and where it has reached full strength, in points from its top.
    var from: CGFloat
    var to: CGFloat
    var strength: Double

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: max(from, 0))
            LinearGradient(stops: (0...8).map { i in
                let t = Double(i) / 8
                return .init(color: Ink.deep.opacity(t * t * (3 - 2 * t)), location: t)
            }, startPoint: .top, endPoint: .bottom).frame(height: max(to - from, 0))
            Ink.deep
        }
        .opacity(strength)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
