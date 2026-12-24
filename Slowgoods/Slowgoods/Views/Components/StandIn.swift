import SwiftUI

extension EnvironmentValues {
    /// True inside a page that is still loading. Words are drawn as bars and objects as outlines, by the very
    /// views that will show the real ones, so nothing moves when they arrive.
    @Entry var isStandIn = false
}

extension View {
    /// Turns a view full of made-up contents into the pale shape of itself, with a light passing over it.
    /// `label` is all that VoiceOver hears.
    func standIn(_ label: String) -> some View { modifier(StandInModifier(label: label)) }
}

private struct StandInModifier: ViewModifier {
    let label: String

    func body(content: Content) -> some View {
        content
            .environment(\.isStandIn, true)
            .overlay { PassingLight().blendMode(.sourceAtop) }
            // Only what is in here can be lit, never the page behind it. So nothing in here may paint the ground.
            .compositingGroup()
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// A slow, leaning band of light, as a car's lamps throw along a gallery wall. It is placed on the screen, not on
/// the view it lights, so every part of a page is lit by the same one.
private struct PassingLight: View {
    @Environment(\.motion) private var motion

    private static let period = 3.4, width = 300.0, lean = Angle.degrees(14)
    /// From just off one side of the widest phone to just off the other.
    private static let path = -320.0...760.0

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            TimelineView(.animation(minimumInterval: 1 / 30, paused: motion.isReduced)) { timeline in
                Rectangle()
                    .fill(.paleLit)
                    .mask {
                        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.35), location: 0.28), .init(color: .black, location: 0.5),
                                               .init(color: .black.opacity(0.35), location: 0.72), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
                    }
                    .frame(width: Self.width, height: 4000)
                    .rotationEffect(Self.lean)
                    .position(x: place(timeline.date) - frame.minX, y: 420 - frame.minY)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    /// Told by the clock, so a page opened half way through a pass joins it. Held still under Reduce Motion.
    private func place(_ date: Date) -> Double {
        guard !motion.isReduced else { return 250 }
        let part = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.period) / Self.period
        return Self.path.lowerBound + (Self.path.upperBound - Self.path.lowerBound) * part
    }
}

/// What a page is laid out with before its own contents are known: the first-launch shop, whose names and
/// numbers are ordinary lengths. None of it can be read.
@MainActor
enum StandIn {
    private static let file = ShopFile.seeded()
    static let catalogue = Catalogue.seed
    static let look = ShopViewModel.looks(in: catalogue).first
    static let bag = BagContents(file.bag, catalogue: catalogue, pricing: .standard)
    static let searches = file.searches

    /// What a search will probably find. With nothing to go on, a few of everything.
    static func found(by filter: ShopFilter) -> [Product] {
        let found = filter.apply(to: catalogue.products)
        return Array((found.isEmpty ? catalogue.products : found).prefix(12))
    }

    static let saved = file.saved.compactMap { SavedViewModel.Row($0, in: catalogue) }
    static let orders = OrdersViewModel.Orders(file.orders.map { OrdersViewModel.Row($0, at: Date(), calendar: .current) })
}
