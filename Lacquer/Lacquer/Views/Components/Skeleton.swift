import SwiftUI

/// Outlines of what is coming, with one lamp passing slowly behind them.
///
/// Most loads are over before this could be seen, so nothing shows for the first third of a second.
struct Skeleton<Marks: View>: View {
    /// How far across the lamp reaches, in points.
    var reach: CGFloat = 250
    @ViewBuilder var marks: Marks

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false

    var body: some View {
        ZStack {
            marks.opacity(0.10)
            TimelineView(.animation(paused: reduceMotion || !isShown)) { timeline in
                let share = SkeletonTiming.share(at: timeline.date), x = reduceMotion ? 0.42 : -0.5 + 2.0 * share
                marks.opacity(palette.isNight ? 0.62 : 0.40)
                    .mask {
                        RadialGradient(stops: (0...8).map { .init(color: .black.opacity(pow(cos(Double($0) / 8 * .pi / 2), 2)), location: Double($0) / 8) },
                                       center: UnitPoint(x: x, y: 0.42), startRadius: 0, endRadius: reach)
                    }
            }
        }
        .foregroundStyle(palette.ink.opacity(0.7))
        .opacity(isShown ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
        .accessibilityHidden(!isShown)
        .task {
            try? await Task.sleep(for: SkeletonTiming.patience)
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.5)) { isShown = true } }
        }
    }
}

enum SkeletonTiming {
    static let patience = Duration.milliseconds(300)
    /// Seconds from one pass of the lamp to the next.
    static let period = 4.6

    static func share(at date: Date) -> Double { date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period }
}

/// Where a line of words will be. It is as tall as real words in the same style, so it grows with the text size.
struct SkeletonLine: View {
    var style: TypeStyle
    var width: CGFloat

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        Text(" ").type(style).frame(width: width * min(scale, 1.35), alignment: .leading)
            .overlay(alignment: .leading) { Capsule().frame(height: max(style.size * 0.52 * min(scale, style.ceiling), 7)) }
    }
}

/// Rows of a list that has not arrived.
struct SkeletonRows: View {
    var count: Int
    var hasDisc = false

    /// Different lengths, because names are.
    private static let widths: [CGFloat] = [148, 104, 176, 126, 160, 112, 140]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                HStack(spacing: 16) {
                    if hasDisc { Circle().strokeBorder(lineWidth: 1).frame(width: 54, height: 54) }
                    VStack(alignment: .leading, spacing: 0) {
                        SkeletonLine(style: hasDisc ? .heading : .body, width: Self.widths[index % Self.widths.count])
                        if hasDisc { SkeletonLine(style: .label, width: Self.widths[(index + 2) % Self.widths.count] * 0.7) }
                    }
                    Spacer(minLength: 0)
                    SkeletonLine(style: .figure, width: 30)
                }
                .frame(minHeight: hasDisc ? 72 : 52)
            }
        }
    }
}

/// The shelf before the records are known: where they will stand, their name, and what is on the one in front.
struct ShelfSkeleton: View {
    var layout: StageLayout

    var body: some View {
        Skeleton(reach: layout.size.width * 0.62) {
            ZStack(alignment: .topLeading) {
                ForEach(-5..<6) { offset in
                    let stance = Stance(Double(offset), radius: layout.shelfRadius), radius = layout.shelfRadius * stance.scale
                    Ellipse().strokeBorder(lineWidth: 1)
                        .frame(width: max(radius * 2 * cos(stance.turn), 8), height: radius * 2)
                        .position(x: layout.facing.x + stance.x, y: layout.floor - stance.back - radius)
                        .opacity(1 / Double(1 + abs(offset)))
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            SkeletonLine(style: .display, width: layout.size.width * 0.46)
                            SkeletonLine(style: .body, width: layout.size.width * 0.34)
                        }
                        Spacer(minLength: 0)
                        Circle().strokeBorder(lineWidth: 1).frame(width: 60, height: 60)
                    }
                    .padding(.bottom, 20)
                    HStack {
                        SkeletonLine(style: .heading, width: 62)
                        Spacer(minLength: 0)
                        SkeletonLine(style: .figure, width: 40)
                    }
                    .padding(.bottom, 4)
                    SkeletonRows(count: 4)
                }
                .padding(.horizontal, StageLayout.margin).padding(.top, layout.titleTop)
            }
            .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .top).clipped()
    }
}

/// The same for the list.
struct ListSkeleton: View {
    var layout: StageLayout

    var body: some View {
        Skeleton(reach: layout.size.width * 0.62) {
            VStack(alignment: .leading, spacing: 14) {
                SkeletonLine(style: .body, width: 170).frame(minHeight: 52)
                SkeletonRows(count: 8, hasDisc: true)
            }
            .padding(.horizontal, StageLayout.margin).padding(.top, layout.top + 62)
            .frame(width: layout.size.width, height: layout.size.height, alignment: .top).clipped()
        }
    }
}

/// The player before it knows what was on it.
struct DeckSkeleton: View {
    var layout: StageLayout

    var body: some View {
        let deck = layout.deck
        Skeleton(reach: layout.size.width * 0.7) {
            ZStack(alignment: .topLeading) {
                ForEach([1.0, 0.34], id: \.self) { part in
                    Circle().strokeBorder(lineWidth: 1).frame(width: deck.radius * 2 * part, height: deck.radius * 2 * part).position(deck.centre)
                }
                VStack(alignment: .leading, spacing: 0) {
                    SkeletonLine(style: .title, width: layout.size.width * 0.42)
                    SkeletonLine(style: .body, width: layout.size.width * 0.30)
                    Capsule().frame(height: 1.5).padding(.top, 28)
                }
                .padding(.horizontal, StageLayout.margin).padding(.top, layout.wordsTop)
                Circle().strokeBorder(lineWidth: 1).frame(width: 64, height: 64)
                    .position(x: layout.size.width / 2, y: layout.size.height - max(layout.bottom, 16) - 30)
            }
            .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        }
    }
}

/// The stack before it has been counted.
struct ListeningSkeleton: View {
    var layout: StageLayout

    var body: some View {
        Skeleton(reach: layout.size.width * 0.62) {
            ZStack(alignment: .topLeading) {
                StackOutline().stroke(lineWidth: 1).frame(width: layout.shelfRadius * 1.72, height: (layout.floor - layout.top - 116) * 0.86)
                    .frame(maxWidth: .infinity).frame(height: layout.floor, alignment: .bottom)
                VStack(alignment: .leading, spacing: 0) {
                    SkeletonLine(style: .display, width: layout.size.width * 0.5).padding(.bottom, 3)
                    SkeletonLine(style: .body, width: layout.size.width * 0.66).padding(.bottom, 20)
                    SkeletonRows(count: 4)
                }
                .padding(.horizontal, StageLayout.margin).padding(.top, layout.titleTop)
            }
            .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading).clipped()
        }
    }
}
