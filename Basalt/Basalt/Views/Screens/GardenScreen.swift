import SwiftUI

/// Every day as one strip of sand, today at the foot of it.
struct GardenScreen: View {
    var model: GardenViewModel
    var router: Router
    var pebble: Pebble
    /// Goes home with a project already chosen.
    var onStart: (Project.ID?) -> Void

    @Environment(\.palette) private var palette
    /// How far down the name of the page reaches, which depends on the text size.
    @State private var headerHeight: CGFloat = 78

    var body: some View {
        SandPage(router: router, pebble: pebble) {
            LoadingStage(isLoading: isLoading) {
                GardenOutline(filter: model.onlyProject?.name)
            } content: {
                switch model.state {
                case .loading: Color.clear
                case .empty:
                    VStack(spacing: 0) {
                        header(streak: 0)
                        if let project = model.onlyProject {
                            StateMessage(stone: project.stone, title: "Nothing on \(project.name) yet", message: "Its first session will lie here.",
                                         actionTitle: "Start a session") { onStart(project.isArchived ? nil : project.id) }
                        } else {
                            StateMessage(title: "The garden is empty", message: "Every session you finish leaves a stone here.",
                                         actionTitle: "Start a session") { onStart(nil) }
                        }
                    }
                case .failed(let failure):
                    StateMessage(failure: failure, retry: model.retry) { router.sheet = .startOver }
                case .loaded(let content):
                    GardenStrip(content: content, top: headerHeight, timeZone: model.time.timeZone, onOpen: { router.sheet = .session($0) }, onStart: { onStart(content.only?.id) })
                        .overlay(alignment: .top) {
                            header(streak: content.streak).onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
                        }
                }
            }
        }
        .task { await model.observe() }
    }

    private var isLoading: Bool { if case .loading = model.state { true } else { false } }

    private func header(streak: Int) -> some View {
        GardenHeader(streak: streak, filter: model.onlyProject?.name) { router.sheet = .gardenFilter }
    }
}

/// The name of the place, and which stones are in it.
private struct GardenHeader: View {
    var streak: Int
    var filter: String?
    var onFilter: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if typeSize.isAccessibilitySize {
                name
                filterButton
            } else {
                HStack(alignment: .firstTextBaseline) {
                    name
                    Spacer(minLength: Metrics.small)
                    filterButton
                }
            }
            Text(streak > 1 ? "\(Wording.plural(streak, "day")) in a row" : "One ring for every five minutes")
                .textStyle(.caption).foregroundStyle(palette.textQuiet.color)
        }
        .layOnSand(palette)
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var name: some View {
        Text("Garden").textStyle(.display).foregroundStyle(palette.text.color).accessibilityAddTraits(.isHeader)
    }

    private var filterButton: some View {
        Button(action: onFilter) {
            HStack(spacing: 6) {
                Text(filter ?? "All projects").textStyle(.body).lineLimit(typeSize.isAccessibilitySize ? 2 : 1).multilineTextAlignment(.leading)
                IconView(.down, size: 16).opacity(0.7)
            }
            .foregroundStyle(palette.text.color)
            .frame(minHeight: Metrics.target)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Showing \(filter ?? "all projects")")
        .accessibilityHint("Narrows the garden to one project")
    }
}

private struct GardenStrip: View {
    var content: GardenContent
    var top: CGFloat
    var timeZone: TimeZone
    var onOpen: (Session.ID) -> Void
    var onStart: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 22
    @ScaledMetric(relativeTo: .footnote) private var captionSize: CGFloat = 14

    var body: some View {
        GeometryReader { proxy in
            let layout = layout(width: proxy.size.width)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(layout.plots) { plot in
                        GardenPlotView(plot: plot, width: proxy.size.width, today: content.today, timeZone: timeZone,
                                       isFirst: plot.id == layout.plots.first?.id, isLast: plot.id == layout.plots.last?.id, onOpen: onOpen, onStart: onStart)
                    }
                }
                // Lets the oldest day come out from under the name of the page, and today clear the low row.
                .padding(.top, top + 20)
                .padding(.bottom, Metrics.large)
            }
            .defaultScrollAnchor(.bottom)
            .scrollIndicators(.hidden)
        }
        .mask {
            VStack(spacing: 0) {
                Color.clear.frame(height: top + 12)
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 50)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 34)
            }
        }
    }

    private func layout(width: CGFloat) -> GardenLayout {
        let title = min(titleSize, TextStyle.title.spec.maximum), caption = min(captionSize, TextStyle.caption.spec.maximum)
        return GardenLayout(content.strip, width: width,
                            label: { stretch in
                                let date = GardenLayout.width(ofDate: Wording.day(stretch.first, today: content.today), size: title)
                                return CGSize(width: typeSize.isAccessibilitySize ? width : Metrics.margin + max(date, title * 5) + 8,
                                              height: 20 + (title + caption) * 1.25 + 12)
                            },
                            quiet: 58 + caption * 1.5, today: content.today, emptyToday: 190 + (title * 2 + 22) * 1.2)
    }
}

/// Three days of nothing in particular, laid out as the last three will be.
private struct GardenOutline: View {
    var filter: String?

    private static let strip: [Stretch] = {
        let project = SampleGarden.projects[0]
        return [[25, 50, 25, 25], [25, 25, 50], [25, 50, 25]].enumerated().map { index, lengths in
            let day = Day(number: index), start = Date(timeIntervalSince1970: Double(index) * 86_400)
            return Stretch(first: day, last: day, stones: lengths.enumerated().map { place, minutes in
                GardenStone(session: Session(id: outlineID(index * 10 + place), projectID: project.id, startedAt: start, endedAt: start,
                                             focused: Double(minutes) * 60, planned: Double(minutes) * 60), project: project)
            })
        }
    }()

    private static func outlineID(_ number: Int) -> UUID { UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(number))) }

    var body: some View {
        GeometryReader { proxy in
            let layout = GardenLayout(Self.strip, width: proxy.size.width, label: { _ in CGSize(width: 172, height: 78) }, quiet: 80, today: Day(number: 2), emptyToday: 240)
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(layout.plots) { plot in
                        ZStack(alignment: .topLeading) {
                            Color.clear
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Wednesday").textStyle(.title)
                                Text("1 h 40 min").textStyle(.caption)
                            }
                            .padding(.leading, Metrics.margin).padding(.top, 20)
                            ForEach(plot.places) { place in
                                StoneView(pebble: place.stone.project.stone, mood: .settled, radius: place.radius).position(place.centre)
                            }
                        }
                        .frame(height: plot.height)
                    }
                }
                .padding(.bottom, Metrics.large)
                .frame(height: proxy.size.height, alignment: .bottom)
                .mask(alignment: .bottom) {
                    LinearGradient(stops: [.init(color: .clear, location: 0.10), .init(color: .black, location: 0.2)], startPoint: .top, endPoint: .bottom)
                }
                GardenHeader(streak: 0, filter: filter) {}
            }
        }
    }
}

#if DEBUG
#Preview("Garden, dark") { PreviewStage(.loaded, arguments: ["-screen", "garden"]) { RootView(app: $0) } }
#Preview("Garden, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-screen", "garden"]) { RootView(app: $0) } }
#Preview("Garden, loading, dark") { PreviewStage(.loading, arguments: ["-screen", "garden"]) { RootView(app: $0) } }
#Preview("Garden, loading, light") { PreviewStage(.loading, scheme: .light, arguments: ["-screen", "garden"]) { RootView(app: $0) } }
#Preview("Garden, empty, dark") { PreviewStage(.empty, arguments: ["-screen", "garden"]) { RootView(app: $0) } }
#Preview("Garden, empty, light") { PreviewStage(.empty, scheme: .light, arguments: ["-screen", "garden"]) { RootView(app: $0) } }
#Preview("Garden, error, dark") { PreviewStage(.error, arguments: ["-screen", "garden"]) { RootView(app: $0) } }
#Preview("Garden, error, light") { PreviewStage(.error, scheme: .light, arguments: ["-screen", "garden"]) { RootView(app: $0) } }
#Preview("Garden, a day not begun") { PreviewStage(.loaded, arguments: ["-screen", "garden", "-today", "empty"]) { RootView(app: $0) } }
#Preview("Garden, a project without sessions") { PreviewStage(.loaded, scheme: .light, arguments: ["-screen", "garden", "-only", "none"]) { RootView(app: $0) } }
#endif
