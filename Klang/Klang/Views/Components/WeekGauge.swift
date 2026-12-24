import SwiftUI

/// The week on a machined ring. Each muscle group is a length of the channel, and the further the week has gone
/// the hotter the end of it glows. Drag round the ring, or tap a name, to read one group.
struct WeekGauge: View {
    let week: WeekLoad
    let unit: WeightUnit
    /// Leaves room for three lifts above the start button on a 402 pt phone, and two on a 375 pt one.
    static let width: CGFloat = 256
    @State private var level = 0.0
    @State private var selected: MuscleGroup?
    @State private var light = 0.0
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 10) {
            ring
            if !week.shares.isEmpty { if typeSize.isAccessibilitySize { summary } else { shares } }
        }
        .sensoryFeedback(.selection, trigger: selected)
        .onAppear {
            withAnimation(motion.warm) {
                level = 1
                light = 1
            }
        }
    }

    // MARK: Ring

    private var ring: some View {
        GeometryReader { proxy in
            ZStack {
                RingSteel(studio: studio)
                RingScale()
                RingHeat(arcs: arcs, level: level, tip: 0.3 + 0.64 * week.effort, root: 0.26)
                    .animation(motion.swap, value: selected)
                readout.frame(width: proxy.size.width * RingShape.dial * 0.86)
            }
            .contentShape(Circle())
            .onSidewaysDrag({ select(at: $0.location, in: proxy.size) }, ended: { _ in release() })
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                let group = group(at: tap.location, in: proxy.size)
                withAnimation(motion.swap) { selected = group == selected ? nil : group }
            })
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: Self.width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weight moved in the last seven days")
        .accessibilityValue("\(WeightFormat.total(kilograms: week.total, in: unit)) \(unit.name.lowercased()). \(comparison)")
    }

    /// The softbox swings into place as the gauge rises, so the first thing the steel does is catch the light.
    private var studio: Studio {
        var studio = palette.studio
        studio.lightX = 0.9 + (studio.lightX - 0.9) * light
        studio.lightY = -0.35 + (studio.lightY + 0.35) * light
        return studio
    }

    private var arcs: [RingHeat.Arc] {
        var start = 0.0
        return week.shares.map { share in
            defer { start += share.kilograms / week.fullScale }
            return RingHeat.Arc(from: start, to: start + share.kilograms / week.fullScale,
                                emphasis: selected == nil || selected == share.group ? 1 : 0)
        }
    }

    private var readout: some View {
        let share = week.shares.first { $0.group == selected }
        return VStack(spacing: 3) {
            Text(WeightFormat.total(kilograms: share?.kilograms ?? week.total, in: unit))
                .type(.reading).lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(motion.isReduced ? .opacity : .numericText(value: share?.kilograms ?? week.total))
            Text(share.map { "\(unit.symbol), \($0.group.name.lowercased())" } ?? "\(unit.symbol) in 7 days")
                .type(.label).foregroundStyle(quiet)
                .id(selected).transition(motion.replacement)
            Text(comparison).type(.small).foregroundStyle(quiet).padding(.top, 5)
                .opacity(selected == nil ? 1 : 0)
        }
        .foregroundStyle(palette.ink.color)
        .multilineTextAlignment(.center)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// Secondary text that sits on the metal, which is darker than the page in light and lighter than it in dark.
    private var quiet: Color { palette.ink.color.opacity(palette.isBright ? 0.78 : 0.68) }

    private var comparison: String {
        guard week.total > 0 else { return "Nothing lifted yet" }
        guard let change = week.change else { return "Your first week" }
        let percent = Int((abs(change) * 100).rounded())
        return percent < 3 ? "A usual week" : "\(percent)% \(change > 0 ? "over" : "under") usual"
    }

    // MARK: Groups

    private var shares: some View {
        HStack(spacing: 0) {
            ForEach(week.shares) { share in
                let isLit = selected == nil || selected == share.group
                Button {
                    withAnimation(motion.swap) { selected = selected == share.group ? nil : share.group }
                } label: {
                    VStack(spacing: 2) {
                        Text(percent(share)).type(.labelStrong).monospacedDigit()
                            .foregroundStyle((isLit ? palette.ink : palette.inkSoft).color)
                        Text(share.group.name).type(.small).foregroundStyle(palette.inkSoft.color)
                    }
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(QuietStyle())
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(selected == share.group ? .isSelected : [])
            }
        }
    }

    /// Four names do not fit side by side at the largest text sizes, and one under another they push the lifts
    /// off the screen. The ring still reads each group out when it is touched.
    @ViewBuilder private var summary: some View {
        if let share = week.shares.first(where: { $0.group == selected }) ?? week.shares.max(by: { $0.kilograms < $1.kilograms }) {
            Text("\(selected == nil ? "Mostly \(share.group.name.lowercased())" : share.group.name), \(percent(share))")
                .type(.label).foregroundStyle(palette.inkSoft.color).lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    private func percent(_ share: WeekLoad.Share) -> String { "\(Int((share.kilograms / week.total * 100).rounded()))%" }

    // MARK: Reading

    private func group(at point: CGPoint, in size: CGSize) -> MuscleGroup? {
        guard let share = RingShape.share(at: point, in: size) else { return nil }
        return zip(arcs, week.shares).first { share <= $0.0.to }?.1.group
    }

    private func select(at point: CGPoint, in size: CGSize) {
        guard let group = group(at: point, in: size), group != selected else { return }
        withAnimation(motion.swap) { selected = group }
    }

    private func release() { withAnimation(motion.swap) { selected = nil } }
}

#Preview("Week gauge") {
    let data = SeedData.make(now: Date(), calendar: .current)
    WeekGauge(week: WeekLoad(sessions: data.sessions, now: Date(), calendar: .current), unit: .kilograms)
        .padding(30).frame(maxHeight: .infinity).background { Ground() }
}
