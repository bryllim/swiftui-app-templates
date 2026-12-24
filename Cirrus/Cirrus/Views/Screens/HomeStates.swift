import SwiftUI

/// Weather for the screens that have none: the window is never blank.
extension Conditions {
    private static func still(cloud: Double, fog: Double) -> Conditions {
        Conditions(temperature: 15, feelsLike: 15, cloud: cloud, rain: 0, fall: .none, chance: 0, thunder: 0, fog: fog, wind: 1, windFrom: 240,
                   humidity: 0.5, pressure: 1016, visibility: 20)
    }

    /// One small fair-weather cloud with the sky to itself: nothing here yet.
    static let small = still(cloud: 0.45, fog: 0)
    /// Fog over everything: something went wrong.
    static let lost = still(cloud: 0.5, fog: 1)
    /// Neither one thing nor the other: still looking.
    static let gathering = still(cloud: 0.232, fog: 0)
}

extension Place {
    /// For a window that has no place to look out of yet.
    static let nowhere = Place(id: "nowhere", name: "", region: "", latitude: 40, longitude: 0, zone: "GMT")
    /// With no place there is no time of day either, so it is always the same late summer afternoon there, when the
    /// low sun catches the wisps.
    static let nowhereHour = Date(timeIntervalSince1970: 1_782_065_400)
}

/// Where the words of the home screen fall, in shares of it.
enum Areas {
    /// The clock on the left and the signal and battery on the right, which take the same ink as the words under them.
    static let status = [CGRect(x: 0.06, y: 0.004, width: 0.28, height: 0.058), CGRect(x: 0.68, y: 0.004, width: 0.26, height: 0.058)]
    static let header = CGRect(x: 0, y: 0.07, width: 0.5, height: 0.05)
    static let icons = CGRect(x: 0.74, y: 0.07, width: 0.22, height: 0.05)
    /// The name of the time in the middle, and the hours right across.
    static func ruler(from top: CGFloat = 0.832) -> [CGRect] {
        [CGRect(x: 0.32, y: top, width: 0.36, height: max(0.88 - top, 0.02)), CGRect(x: 0, y: 0.88, width: 1, height: 0.08)]
    }
    /// The button that leads back to now, on whichever side now lies.
    static let nowOnLeft = CGRect(x: 0.04, y: 0.84, width: 0.16, height: 0.03)
    static let nowOnRight = CGRect(x: 0.80, y: 0.84, width: 0.16, height: 0.03)
}

/// The free sky between the words at the top and those at the bottom, in shares of the screen.
struct Gap: Equatable {
    var top: CGFloat
    var bottom: CGFloat

    /// The least the cloud needs to itself.
    static let room: CGFloat = 0.32
    /// Words that reach down to the cloud push it lower, instead of being laid over it.
    var drop: CGFloat { max(top + Self.room / 2 - 0.545, 0) }
}

/// The part of a page left to the cloud, which answers a touch there.
struct CloudSpace: View {
    var least: CGFloat
    var motion: PageMotion

    @Environment(\.haptics) private var haptics

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity, minHeight: least, maxHeight: .infinity)
            .contentShape(.rect)
            .onTapGesture {
                haptics?.settle()
                motion.touch()
            }
            .accessibilityHidden(true)
    }
}

/// An empty or failed home: the sky says it first, then a sentence, then one way on.
struct HomeMessage: View {
    var now: Date
    var place: Place?
    var weather: Conditions
    /// Size of the cloud. With nowhere to be, it is a small one.
    var scale: CGFloat = 1
    var title: String
    var message: String
    var action: String
    var perform: () -> Void
    /// Given only when trying again cannot help.
    var startOver: (() -> Void)?

    @State private var motion = PageMotion()
    @State private var gap = Gap(top: 0.30, bottom: 0.86)

    var body: some View {
        Window(date: place == nil ? Place.nowhereHour : now, place: place ?? .nowhere, conditions: weather, above: [CGRect(x: 0, y: 0.12, width: 0.86, height: max(gap.top - 0.12, 0.1))],
               below: [CGRect(x: 0.06, y: startOver == nil ? 0.86 : 0.80, width: 0.88, height: startOver == nil ? 0.08 : 0.16)], drop: gap.drop, scale: scale, motion: weather.fog > 0.5 ? nil : motion) { inks, pane in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(title).typeStyle(.title).accessibilityAddTraits(.isHeader)
                        Text(message).typeStyle(.body)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 330, alignment: .leading)
                    .foregroundStyle(inks.above.color)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("page")).maxY } action: { gap.top = $0 / max(pane.size.height, 1) }
                    CloudSpace(least: pane.size.height * Gap.room, motion: motion)
                    VStack(spacing: 4) {
                        PrimaryButton(title: action, action: perform)
                        if let startOver { QuietButton(title: "Start with no places", action: startOver) }
                    }
                    .environment(\.ink, inks.below)
                    .foregroundStyle(inks.below.color)
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, pane.insets.top + 56)
                .padding(.bottom, pane.insets.bottom + 12)
                .frame(minHeight: pane.size.height)
                .coordinateSpace(.named("page"))
                .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .scrollView).minY } action: { motion.offset = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// Home while its weather is on the way: the cloud gathers, and bars hold the places of the words.
struct HomeWaiting: View {
    var place: Place?
    var now: Date

    @ScaledMetric(relativeTo: .caption2) private var label: CGFloat = 12

    var body: some View {
        Window(date: place == nil ? Place.nowhereHour : now, place: place ?? .nowhere, conditions: .gathering, above: [Areas.header, CGRect(x: 0, y: 0.12, width: 0.86, height: 0.22)], below: Areas.ruler()) { inks, pane in
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(place?.name ?? " ").typeStyle(.heading).frame(minHeight: Metrics.target).foregroundStyle(inks.above.color)
                    HeroTemperature(degrees: 20).hidden().overlay(alignment: .leading) { Bar(share: 0.92, rounding: 14) }.padding(.vertical, 2)
                    BarText("Some cloud, dry all day", style: .sentence)
                }
                .environment(\.ink, inks.above)
                Spacer(minLength: 0)
                VStack(spacing: 4) {
                    BarText("Now", style: .heading)
                    BarText("Sunday, June 21", style: .caption)
                }
                .frame(maxWidth: .infinity, minHeight: Metrics.target)
                .padding(.bottom, TimeRuler.height(label: label) + 40)
                .environment(\.ink, inks.below)
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.top, pane.insets.top)
            .padding(.bottom, pane.insets.bottom)
            .frame(width: pane.size.width, height: pane.size.height, alignment: .topLeading)
            .waiting("Fetching the weather")
        }
    }
}

#if DEBUG
#Preview("Empty") { PreviewStage(.empty) }
#Preview("Empty, light") { PreviewStage(.empty, scheme: .light) }
#Preview("Loading") { PreviewStage(.loading) }
#Preview("Loading, light") { PreviewStage(.loading, scheme: .light) }
#Preview("Error") { PreviewStage(.error) }
#Preview("Error, light") { PreviewStage(.error, scheme: .light) }
#Preview("Out of date") { PreviewStage(.stale) }
#endif
