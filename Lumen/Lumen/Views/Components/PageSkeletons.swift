import SwiftUI

/// The year with every day still dark.
struct YearSkeleton: View {
    var year: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Metrics.hair) {
                SkeletonBar(String(year), .title)
                SkeletonBar("31 full days so far", .body)
            }
            .frame(maxWidth: .infinity, minHeight: YearLayout.headerHeight, alignment: .topLeading)
            .modifier(YearLayout.HeaderInsets())
            days.modifier(YearLayout.FieldInsets())
            ScrollView(.horizontal) {
                SkeletonChoices(options: ["All", "Stretch", "Drink water", "Run", "Read ten pages"], isLine: true)
                    .padding(.horizontal, Metrics.margin)
            }
            .scrollDisabled(true)
            .scrollIndicators(.hidden)
            .mask { YearLayout.StripFade() }
        }
    }

    private var days: some View {
        DayDots(year: year)
    }

    private struct DayDots: View {
        var year: Int

        @Environment(\.palette) private var palette
        @Environment(\.isCatchingLight) private var isCatchingLight

        var body: some View {
            Canvas { context, size in
                let newYear = Day(year, 1, 1)
                let grid = YearGrid(size: size, count: Day(year + 1, 1, 1) - newYear)
                let unit = min(grid.cell.width, grid.cell.height, 24)
                // Under the light a dark day shows as large as a day that was partly done.
                let dot = unit * (isCatchingLight ? 0.2 : 0.12)
                let color = isCatchingLight ? Color.black : palette.outline.opacity(0.62).color
                for index in 0..<grid.count {
                    let center = grid.center(of: index)
                    context.fill(Path(ellipseIn: CGRect(x: center.x - dot / 2, y: center.y - dot / 2, width: dot, height: dot)),
                                 with: .color(color))
                    if (newYear + index).dayOfMonth == 1 {
                        context.fill(Path(roundedRect: CGRect(x: 0, y: center.y - 2.5, width: 20, height: 5), cornerRadius: 2.5),
                                     with: .style(isCatchingLight ? AnyShapeStyle(.black) : AnyShapeStyle(palette.text.opacity(0.09).color)))
                    }
                }
            }
        }
    }
}

/// One habit: a flat thread where the curve will be, over twelve weeks of dark days.
struct HabitDetailSkeleton: View {
    var known: HomeHabit?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Metrics.small) {
                SkeletonBar(known?.name ?? "Drink water", .display)
                SkeletonBar(known?.routine ?? "Every day", .body)
            }
            .padding(.top, Metrics.small)
            VStack(spacing: 10) {
                curve.frame(height: CurveLayout.height)
                Text("0").textStyle(.small).hidden().frame(minHeight: LightCurve.monthHeight)
            }
            .padding(.top, Metrics.wide)
            reading.padding(.top, Metrics.medium)
            VStack(alignment: .leading, spacing: 10) {
                SkeletonBar("Done 26 of 28 times in the last four weeks, up from 18 of 28 in the four before.", .heading)
                SkeletonBar("23 days in a row, 91 at best. 328 days in all since January 4.", .body)
            }
            .padding(.top, Metrics.wide)
            SkeletonField(like: "Add a note", style: .body).padding(.top, Metrics.wide)
            VStack(spacing: 0) {
                SkeletonRow("See its whole year")
                SkeletonRow("Pause")
                SkeletonRow("Delete")
            }
            .padding(.top, Metrics.wide)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metrics.margin)
    }

    private var curve: some View {
        GeometryReader { proxy in
            let layout = CurveLayout(width: proxy.size.width, weeks: HabitDetailContent.weekCount)
            let end = CGPoint(x: layout.x(ofWeek: layout.weeks - 1), y: layout.y(ofBrightness: 0.5))
            Path { path in
                path.move(to: CGPoint(x: layout.x(ofWeek: 0), y: end.y))
                path.addLine(to: end)
            }
            .stroke(MarkStyle(faint: 0.18), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            SkeletonDisc(diameter: CurveLayout.disc).position(end)
            ForEach(0..<layout.weeks, id: \.self) { week in
                ForEach(0..<7) { day in SkeletonDot(diameter: 4).position(layout.center(ofDay: day, inWeek: week)) }
            }
        }
    }

    private var reading: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Metrics.medium))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                SkeletonBar("Today", .body)
                SkeletonBar("Still open", .caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            SkeletonBar("Mark done", .body).frame(minWidth: Metrics.target, minHeight: Metrics.target)
        }
        .frame(minHeight: 52)
    }
}

struct SettingsSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.wide) {
            SkeletonBar("Settings", .heading)
            VStack(alignment: .leading, spacing: 0) {
                SkeletonBar("3 am", .figure).lineLimit(1)
                SkeletonTrack(count: DayClock.rolloverRange.count, index: LumenSettings().rolloverHour)
                    .padding(.vertical, Metrics.small)
                SkeletonBar("When your day ends. Anything you do before then counts for the day before.", .body)
            }
            SkeletonChoices(title: "Appearance", options: ["Automatic", "Dark", "Light"])
            SkeletonChoices(title: "Weeks begin on", options: ["Monday", "Saturday", "Sunday"])
            HStack(spacing: Metrics.medium) {
                VStack(alignment: .leading, spacing: 2) {
                    SkeletonBar("Haptics", .body)
                    SkeletonBar("A tap when a light comes on", .caption)
                }
                Spacer(minLength: 0)
                Capsule().fill(MarkStyle(bright: 0.45)).frame(width: 54, height: 32)
            }
            .frame(minHeight: 56)
            VStack(spacing: 0) {
                SkeletonRow("Reorder habits")
                SkeletonRow("Delete everything")
            }
        }
    }
}
