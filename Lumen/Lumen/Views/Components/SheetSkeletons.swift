import SwiftUI

/// The form, with room for what is already known about a habit being edited.
struct FormSkeleton: View {
    var known: HomeHabit?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            VStack(spacing: 0) {
                SkeletonDisc(diameter: DraftPreview.diameter).modifier(DraftPreview.Surround())
                SkeletonField(like: known?.name ?? "Name", style: .title, alignment: .center)
            }
            VStack(spacing: 2) {
                SkeletonBar(part.name, .body)
                SkeletonTrack(count: DayPart.allCases.count, index: DayPart.allCases.firstIndex(of: part) ?? 0)
            }
            VStack(alignment: .leading, spacing: 2) {
                SkeletonChoices(title: "How often", options: ["Every day", "Some days", "Times a week"])
                if let known, known.schedule != .daily {
                    HStack(spacing: 0) {
                        ForEach(0..<7) { _ in SkeletonDot(diameter: 6).frame(maxWidth: .infinity, minHeight: Metrics.target) }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                SkeletonChoices(title: "What counts as done", options: ["Doing it", "Reaching a number"])
                if let goal = known?.goal { amount(goal) }
            }
        }
    }

    private var part: DayPart { known?.part ?? .morning }

    private func amount(_ goal: Goal) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.small)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Metrics.medium))
        return layout {
            HStack(spacing: 0) {
                SkeletonIcon(icon: .minus)
                SkeletonBar("\(goal.amount)", .title).frame(minWidth: 46)
                SkeletonIcon(icon: .plus)
            }
            .fixedSize()
            .offset(x: -11)
            SkeletonField(like: goal.unit, style: .body)
        }
    }
}

/// The button under the form. The sheet is as tall as what is in it, so this has to be there too.
struct FormFooterSkeleton: View {
    var body: some View {
        Text("Add habit").textStyle(.bodyStrong).hidden()
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background { Capsule().fill(MarkStyle(bright: 0.3)) }
            .padding(.vertical, Metrics.small)
    }
}

/// The habits of one day.
struct DaySkeleton: View {
    var names: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(names.indices, id: \.self) { index in
                HStack(spacing: Metrics.medium) {
                    SkeletonDisc(diameter: Metrics.moon)
                    VStack(alignment: .leading, spacing: 2) {
                        SkeletonBar(names[index], .body)
                        SkeletonBar("Done at 7:10 am", .caption)
                    }
                }
                .padding(.vertical, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The habits waiting to be put in order.
struct ArrangeSkeleton: View {
    var names: [String]

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var scaledHeight = ReorderList.rowHeight

    var body: some View {
        let height = min(scaledHeight, ReorderList.tallestRow)
        VStack(spacing: 0) {
            ForEach(names.indices, id: \.self) { index in
                HStack(spacing: 14) {
                    if !typeSize.isAccessibilitySize { SkeletonDisc(diameter: 30) }
                    SkeletonBar(names[index], .heading).padding(.vertical, Metrics.small)
                    Spacer(minLength: 0)
                    IconView(.grip).foregroundStyle(MarkStyle(faint: 0.2))
                        .frame(width: Metrics.target, height: height)
                        .offset(x: 10)
                }
                .frame(minHeight: height)
            }
        }
    }
}
