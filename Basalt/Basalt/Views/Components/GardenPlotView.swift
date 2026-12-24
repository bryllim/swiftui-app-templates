import Relief
import SwiftUI

/// One stretch of the garden: its piece of sand, the date, and every stone laid down that day.
struct GardenPlotView: View {
    var plot: GardenLayout.Plot
    var width: CGFloat
    var today: Day
    var timeZone: TimeZone
    /// The first and last stretches run out into the sand of the page.
    var isFirst = false
    var isLast = false
    var onOpen: (Session.ID) -> Void
    /// Offered on a day with nothing in it yet.
    var onStart: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale

    /// Sand is painted a little past both ends and trimmed, so that light and shadow carry over the join.
    private static let bleed: CGFloat = 8

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            words
            ForEach(plot.places) { place in stone(place) }
        }
        .frame(width: width, height: plot.height)
        .background(alignment: .top) {
            let picture = Developed(picture: .sand(sand)).offset(y: -Self.bleed).frame(height: plot.height, alignment: .top)
            // Only the ends pay for a mask.
            if isFirst || isLast {
                picture.fadingEdges(top: isFirst ? 40 : 0, bottom: isLast ? 40 : 0)
            } else {
                picture
            }
        }
        .clipped()
        .accessibilityElement(children: .contain)
    }

    private var sand: SandScene {
        .even(size: CGSize(width: width, height: plot.height + Self.bleed * 2), scale: max(displayScale, 2), isDark: palette.isDark,
              plots: plot.places.map { place in
                  .init(centre: CGPoint(x: place.centre.x, y: place.centre.y + Self.bleed),
                        outline: place.stone.project.stone.outline(radius: place.radius), rings: place.rings, spacing: GardenLayout.spacing)
              },
              top: plot.top)
    }

    private var isToday: Bool { plot.stretch.first == today }

    @ViewBuilder
    private var words: some View {
        if !plot.stretch.stones.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(Wording.day(plot.stretch.first, today: today)).textStyle(.title).foregroundStyle(palette.text.color)
                    .accessibilityAddTraits(.isHeader)
                Text(Wording.duration(plot.stretch.minutes)).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                    .accessibilityLabel(Wording.sessions(plot.stretch.stones.count, minutes: plot.stretch.minutes))
            }
            .layOnSand(palette)
            .padding(.leading, Metrics.margin)
            .padding(.top, 20)
        } else if isToday {
            EmptyDay(onStart: onStart).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Text(Wording.gap(from: plot.stretch.first, to: plot.stretch.last)).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                .layOnSand(palette)
                .accessibilityLabel("\(Wording.gap(from: plot.stretch.first, to: plot.stretch.last)), no sessions")
                .padding(.leading, Metrics.margin)
                .frame(maxHeight: .infinity, alignment: .leading)
        }
    }

    private func stone(_ place: GardenLayout.Place) -> some View {
        // A stone is easy to hit because its rings count as part of it, up to where another's begin.
        let side = max(place.reach * 1.7, Metrics.target)
        return Button { onOpen(place.id) } label: {
            // One ended early never got its last ring wet.
            StoneView(pebble: place.stone.project.stone, mood: place.stone.session.isFull ? .awake : .settled, radius: place.radius)
                .frame(width: side, height: side)
                .contentShape(.circle)
        }
        .buttonStyle(StonePressStyle())
        .accessibilityLabel(Wording.stone(place.stone, timeZone: timeZone))
        .accessibilityHint("Opens it to read or correct")
        .position(place.centre)
    }
}

/// A stone sinks a little under the finger.
struct StonePressStyle: ButtonStyle {
    @Environment(\.self) private var environment

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(environment.motion(Motion.tap), value: configuration.isPressed)
    }
}

/// Today, before anything has been done.
private struct EmptyDay: View {
    var onStart: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: Metrics.medium) {
            StoneView(mood: .settled, radius: 30, hasShadow: true)
            VStack(spacing: 0) {
                Text("Nothing yet today").textStyle(.title).foregroundStyle(palette.text.color).layOnSand(palette)
                Button("Start a session", action: onStart).buttonStyle(TextButtonStyle()).layOnSand(palette)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Metrics.margin)
    }
}
