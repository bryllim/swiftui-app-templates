import SwiftUI

/// The trip from top to bottom, hour by hour, with its days on a ruler above.
struct PlanScreen: View {
    let model: PlanViewModel
    let root: RootViewModel

    @ScaledMetric(relativeTo: .footnote) private var textScale: CGFloat = 100
    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @State private var day: Day?
    @State private var hasOpened = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var text: PlanText { PlanText(scale: Double(textScale) / 100, isStacked: typeSize.isAccessibilitySize) }

    var body: some View {
        Group {
            switch model.state {
            case .empty:
                StateMessage(mood: .idle, title: "Nothing planned yet", message: "Flights, trains, beds and tables line up here, hour by hour.",
                             actionTitle: "Plan a trip") { root.show(.tripForm(nil)) }
            case .failed(let failure):
                StateMessage(failure: failure, root: root) { await model.retry() }
            case .loading, .loaded:
                LoadingStage(isLoading: model.state.isLoading) { PlanBones() } content: {
                    if let content = model.state.value { page(content) }
                }
            }
        }
        .task { await model.observe() }
        .task(id: text) { await model.fit(text) }
    }

    private func page(_ content: PlanContent) -> some View {
        VStack(spacing: 0) {
            ScreenTitle(title: content.title, detail: content.dates, onOpen: { root.show(.trips) }) {
                IconButton(icon: .plus, label: "Add to the plan") { root.show(.itemForm(nil, on: day)) }
            }
            ScrollViewReader { reader in
                DayRuler(days: content.days, day: day ?? content.days.first?.day) { chosen in
                    haptics?.tick()
                    withAnimation(environment.motion(Motion.travel)) { reader.scrollTo(PlanPage.id(chosen), anchor: .top) }
                }
                ScrollView {
                    PlanPage(content: content, onOpen: { root.show(.item($0)) }, onAdd: { root.show(.itemForm(nil, on: $0)) },
                             onMove: { item, minutes in Task { await model.move(item, byMinutes: minutes) } })
                        .equatable()
                        // The last row scrolls clear of the arc.
                        .padding(.bottom, NavArc.headroom)
                        .onGeometryChange(for: Day?.self) { proxy in
                            content.day(at: -proxy.frame(in: .named("plan")).minY + 130)
                        } action: { day = $0 }
                }
                .coordinateSpace(.named("plan"))
                .scrollIndicators(.hidden)
                .mask(alignment: .top) {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 14)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .background { Rectangle().padding(.top, 14).ignoresSafeArea() }
                }
                .task {
                    guard !hasOpened else { return }
                    hasOpened = true
                    // The page has to be laid out before it can be scrolled.
                    await Task.yield()
                    // During a trip the page opens on now, with what has just been still in sight.
                    if content.isUnderWay { reader.scrollTo(PlanPage.nowID, anchor: UnitPoint(x: 0.5, y: 0.3)) }
                }
            }
        }
    }
}

/// The days of the trip as the divisions of a ruler. The index stands over the day in view.
private struct DayRuler: View {
    var days: [PlanDay]
    var day: Day?
    var onPick: (Day) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @ScaledMetric(relativeTo: .caption2) private var width: CGFloat = 47
    @Namespace private var space

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(days) { item in
                        Button { onPick(item.day) } label: { label(item) }
                            .buttonStyle(PressStyle())
                            .accessibilityLabel(item.spoken)
                            .accessibilityAddTraits(item.day == day ? [.isSelected] : [])
                            .id(item.day)
                    }
                }
                .padding(.horizontal, Metrics.margin - 14)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onChange(of: day, initial: true) { _, new in
                withAnimation(environment.motion(Motion.settle)) { reader.scrollTo(new, anchor: .center) }
            }
            .animation(environment.motion(Motion.settle), value: day)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(palette.hairline.color).frame(height: 0.5) }
    }

    private func label(_ item: PlanDay) -> some View {
        let isUp = item.day == day
        return VStack(spacing: 0) {
            Text(item.weekday).textStyle(.small).foregroundStyle((isUp ? palette.text : palette.textQuiet).color)
            Text(item.number).textStyle(.heading).foregroundStyle((isUp ? palette.text : palette.textQuiet).color)
            ZStack(alignment: .bottom) {
                DayTicks().fill(palette.outline.opacity(0.7).color).frame(height: 7)
                if isUp {
                    Rectangle().fill(palette.text.color).frame(width: 2, height: 12).matchedGeometryEffect(id: "index", in: space)
                }
            }
            .frame(height: 14, alignment: .bottom)
            .padding(.top, 3)
        }
        .frame(width: min(width, 84))
    }

    /// Midnight, noon and the quarters, with noon under the number.
    private struct DayTicks: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                for index in 0..<8 {
                    let x = rect.width * CGFloat(index) / 8, long = index == 0 || index == 4 ? rect.height : rect.height * 0.5
                    path.addRect(CGRect(x: x - 0.5, y: rect.maxY - long, width: 1, height: long))
                }
            }
        }
    }
}

/// The plan's outline before it is known.
private struct PlanBones: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SkeletonBar("Japan", .title).frame(minHeight: Metrics.target).padding(.leading, Metrics.margin)
            HStack(spacing: 22) { ForEach(0..<7, id: \.self) { _ in SkeletonBar("06", .heading) } }
                .frame(height: 64).padding(.leading, Metrics.margin)
            ForEach(["Train to Heathrow", "Flight to Tokyo", "Kanda Yado", "Soba counter, Yanaka", "Garden and museum"], id: \.self) { title in
                HStack(alignment: .top, spacing: 0) {
                    SkeletonBar("09:35", .bodyStrong).frame(width: PlanColumns(isStacked: false).content - Metrics.margin, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        SkeletonBar(title, .bodyStrong)
                        SkeletonBar("LHR to HND, 13 h", .caption)
                    }
                }
                .padding(.leading, Metrics.margin)
                .padding(.top, 44)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

#if DEBUG
#Preview("Plan, dark") { PreviewStage(.plan) }
#Preview("Plan, light") { PreviewStage(.plan, scheme: .light) }
#Preview("Plan, loading, dark") { PreviewStage(.plan, .loading) }
#Preview("Plan, loading, light") { PreviewStage(.plan, .loading, scheme: .light) }
#Preview("Plan, empty, dark") { PreviewStage(.plan, .empty) }
#Preview("Plan, empty, light") { PreviewStage(.plan, .empty, scheme: .light) }
#Preview("Plan, error, dark") { PreviewStage(.plan, .error) }
#Preview("Plan, error, light") { PreviewStage(.plan, .error, scheme: .light) }
#Preview("Plan, during, dark") { PreviewStage(.plan, when: .during) }
#Preview("Plan, during, light") { PreviewStage(.plan, when: .during, scheme: .light) }
#Preview("Plan, free days, dark") { PreviewStage(.plan, trip: SampleTrips.patagoniaID) }
#Preview("Plan, free days, light") { PreviewStage(.plan, trip: SampleTrips.patagoniaID, scheme: .light) }
#endif
