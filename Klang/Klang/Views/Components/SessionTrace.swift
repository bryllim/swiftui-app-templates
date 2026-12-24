import SwiftUI

/// A session as it happened: one bar per set, standing where it fell in time, as tall as the weight it moved. Drag
/// across it to read any set.
struct SessionTrace: View {
    struct Bar: Identifiable, Equatable {
        let id: LoggedSet.ID
        /// Where in the session, from 0 to 1.
        let time: Double
        /// Share of the most weight moved in one set.
        let height: Double
        let isRecord: Bool
    }

    let bars: [Bar]
    let minutes: Int
    let selected: LoggedSet.ID?
    let select: (LoggedSet.ID?) -> Void
    @State private var level = 0.0
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    init(report: SessionReport, selected: LoggedSet.ID?, select: @escaping (LoggedSet.ID?) -> Void) {
        let sets = report.session.allSets.sorted { $0.completedAt < $1.completedAt }
        let length = max(report.session.duration, 1), most = max(sets.map(\.volumeInKilograms).max() ?? 0, 1)
        bars = sets.map { set in
            Bar(id: set.id, time: min(max(set.completedAt.timeIntervalSince(report.session.startedAt) / length, 0), 1),
                height: set.volumeInKilograms / most, isRecord: report.records[set.id] != nil)
        }
        minutes = Int((length / 60).rounded())
        self.selected = selected
        self.select = select
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                TraceBars(level: level, bars: bars, minutes: minutes, selected: selected)
                    .contentShape(Rectangle())
                    .onSidewaysDrag({ pick(at: $0.location.x, width: proxy.size.width) }, ended: { _ in select(nil) })
                    .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                        let id = nearest(to: tap.location.x, width: proxy.size.width)
                        select(id == selected ? nil : id)
                    })
            }
            .frame(height: 118)
            HStack {
                Text("Start")
                Spacer()
                Text("\(minutes) min")
            }
            .type(.small).foregroundStyle(palette.inkSoft.color)
        }
        .sensoryFeedback(.selection, trigger: selected)
        .onAppear { withAnimation(motion.warm) { level = 1 } }
        // The same sets are listed below, in words.
        .accessibilityHidden(true)
    }

    private func nearest(to x: CGFloat, width: CGFloat) -> LoggedSet.ID? {
        bars.min { abs($0.time * width - x) < abs($1.time * width - x) }?.id
    }

    private func pick(at x: CGFloat, width: CGFloat) {
        let id = nearest(to: x, width: width)
        if id != selected { select(id) }
    }
}

private struct TraceBars: View, Animatable {
    var level: Double
    let bars: [SessionTrace.Bar]
    let minutes: Int
    let selected: LoggedSet.ID?
    @Environment(\.palette) private var palette

    nonisolated var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let floor = size.height - 12
            // A mark for every minute, long at every tenth.
            for minute in 0...max(minutes, 1) {
                let x = size.width * Double(minute) / Double(max(minutes, 1)), isLong = minute % 10 == 0
                context.fill(Path(CGRect(x: min(x, size.width - 1), y: floor + 3, width: 1, height: isLong ? 9 : 4)),
                             with: .color(palette.ink.color.opacity(isLong ? 0.5 : 0.22)))
            }
            for bar in bars {
                let isLit = selected == nil || selected == bar.id
                // They rise one after another, in the order they were lifted.
                let own = min(max(level * 1.6 - bar.time * 0.6, 0), 1)
                let height = max((floor - 6) * bar.height, 3) * own
                let x = min(max(bar.time * size.width - 1.5, 0), size.width - 3)
                let rect = CGRect(x: x, y: floor - height, width: 3, height: height)
                if bar.isRecord {
                    let heat = GraphicsContext.Shading.linearGradient(
                        Gradient(colors: [Heat.color(palette.isBright ? 0.66 : 0.94), Heat.color(0.45)]),
                        startPoint: CGPoint(x: x, y: rect.minY), endPoint: CGPoint(x: x, y: rect.maxY))
                    var glow = context
                    glow.addFilter(.blur(radius: 5))
                    glow.opacity = isLit ? 0.7 : 0.15
                    glow.fill(Path(rect.insetBy(dx: -2, dy: 0)), with: heat)
                    var body = context
                    body.opacity = isLit ? 1 : 0.4
                    body.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: heat)
                } else {
                    context.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .linearGradient(
                        Gradient(colors: [palette.ink.color.opacity(isLit ? 0.92 : 0.28), palette.ink.color.opacity(isLit ? 0.4 : 0.14)]),
                        startPoint: CGPoint(x: x, y: rect.minY), endPoint: CGPoint(x: x, y: rect.maxY)))
                }
            }
        }
    }
}
