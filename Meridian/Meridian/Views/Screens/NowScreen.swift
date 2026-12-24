import SwiftUI

/// What is next, and am I ready for it.
struct NowScreen: View {
    let model: NowViewModel
    let root: RootViewModel

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics

    var body: some View {
        Group {
            switch model.state {
            case .empty:
                StateMessage(mood: .idle, title: "No trips yet", message: "Plan one, and the rings come into line as you get ready for it.",
                             actionTitle: "Plan a trip") { root.show(.tripForm(nil)) }
            case .failed(let failure):
                StateMessage(failure: failure, root: root) { await model.retry() }
            case .loading, .loaded:
                GeometryReader { proxy in page(model.state.value, in: proxy.size) }
            }
        }
        .task { await model.observe() }
        .task { await model.keepTime() }
        .onChange(of: model.state.value?.gyro.mood) { old, new in
            // The moment the last thing is done and every ring comes into line.
            if old == .planning, new == .aligned { haptics?.aligned() }
        }
    }

    /// The instrument is there from the first frame, in the dark, and is lit when the trip has been read.
    private func page(_ content: NowContent?, in size: CGSize) -> some View {
        let diameter = min(size.width - 22, max(size.height * 0.52, 220))
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    if let content {
                        ScreenTitle(title: content.title, onOpen: { root.show(.trips) }) { IconButton(icon: .settings, label: "Settings") { root.show(.settings) } }
                    }
                }
                .frame(minHeight: Metrics.target, alignment: .top)
                .zIndex(1)
                GyroView(state: content?.gyro ?? .waiting, diameter: diameter, hasEntrance: true, label: content.map(NowScreen.describe) ?? "")
                    // The placeholders under it say that the screen is loading, once.
                    .accessibilityHidden(content == nil)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
                LoadingStage(isLoading: content == nil) { bones } content: {
                    if let content { words(content) }
                }
                .padding(.horizontal, Metrics.margin)
            }
            // Room for the last row to scroll clear of the arc.
            .padding(.bottom, NavArc.headroom + Metrics.large)
        }
        .scrollIndicators(.hidden)
    }

    private func words(_ content: NowContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HeadlineView(headline: content.headline)
            if let next = content.next { NextRow(next: next) { root.show(.item(next.id)) }.padding(.top, 14) }
            Group {
                if content.clocks.isEmpty {
                    if case .ahead = content.phase { ReadinessRow(readiness: content.readiness, onOpen: open) }
                } else {
                    ClockRow(clocks: content.clocks)
                }
            }
            .padding(.top, 20)
            if content.gyro.mood == .aligned {
                Text("Everything is booked and packed.").textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, 14)
            }
            if content.next == nil, case .ahead = content.phase {
                Button("Add the first thing") { root.show(.itemForm(nil, on: nil)) }.buttonStyle(PrimaryButtonStyle()).padding(.top, 26)
            }
            if !content.tallies.isEmpty { TallyRow(tallies: content.tallies).padding(.top, 26) }
            if !content.todos.isEmpty { TodoList(todos: content.todos, onOpen: open).padding(.top, 40) }
            VStack(spacing: 0) {
                LinkRow(icon: .money, title: "Money", detail: content.spending) { root.show(.money) }
                LinkRow(icon: .paper, title: "Papers", detail: content.readiness.papers.total == 0 ? "None listed" : "\(content.readiness.papers.done) of \(content.readiness.papers.total) ready") { root.show(.papers) }
            }
            .padding(.top, content.todos.isEmpty ? 26 : 34)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func open(_ part: ReadinessRow.Part) {
        switch part {
        case .booked: root.tab = .plan
        case .papers: root.show(.papers)
        case .packed: root.tab = .pack
        }
    }

    private func open(_ todo: Todo) {
        switch todo.kind {
        case .booking(let id): root.show(.item(id))
        case .paper: root.show(.papers)
        case .bags: root.tab = .pack
        }
    }

    private var bones: some View {
        VStack(alignment: .leading, spacing: 0) {
            SkeletonBar("12", .display)
            SkeletonBar("06:52 Train to Heathrow", .title).padding(.top, 14)
            SkeletonBar("Booked, papers and packed", .body).padding(.top, 30)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What the instrument shows, in words.
    private static func describe(_ content: NowContent) -> String {
        let parts = content.readiness
        return switch content.gyro.mood {
        case .aligned: "Every ring in line. You are ready for \(content.title)."
        case .travelling: "The rings are in line and turning. \(content.title) is under way."
        case .home: "The rings are closed. \(content.title) is over."
        case .idle, .lost: "The instrument, at rest"
        case .planning:
            "The rings for \(content.title). Booked \(parts.booked.done) of \(parts.booked.total), papers \(parts.papers.done) of \(parts.papers.total), packed \(parts.packed.done) of \(parts.packed.total)."
        }
    }
}

private struct HeadlineView: View {
    var headline: Headline

    @Environment(\.palette) private var palette

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) { figure; caption.fixedSize() }
            VStack(alignment: .leading, spacing: 8) { figure; caption.fixedSize(horizontal: false, vertical: true) }
        }
        .accessibilityElement()
        .accessibilityLabel(headline.spoken)
        .accessibilityAddTraits(.isHeader)
    }

    private var figure: some View {
        ClockLabel(time: ClockText(digits: headline.figure, half: headline.suffix), style: .display)
            .foregroundStyle(palette.text.color)
            // The font leaves room for accents that figures never have.
            .padding(.top, -14)
            .padding(.bottom, -16)
            // Large figures carry their side bearing with them. This lines the stroke up with the text below.
            .padding(.leading, -4)
    }

    private var caption: some View {
        Text(headline.caption).textStyle(.heading).foregroundStyle(palette.textQuiet.color)
    }
}

private struct NextRow: View {
    var next: NextThing
    var onOpen: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        Button(action: onOpen) {
            layout {
                SignPlate(time: next.time)
                VStack(alignment: .leading, spacing: 1) {
                    Text(next.title).textStyle(.bodyStrong).foregroundStyle(palette.text.color)
                    Text(next.detail).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                }
                .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next, \(next.title), \(next.detail) at \(next.time.spoken)")
        .accessibilityAddTraits(.isButton)
    }
}

/// Three counts, each on a scale like the ring it belongs to.
private struct ReadinessRow: View {
    enum Part { case booked, papers, packed }

    var readiness: Readiness
    var onOpen: (Part) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(spacing: 18))
        layout {
            Reading(title: "Booked", spoken: "booked", part: readiness.booked) { onOpen(.booked) }
            Reading(title: "Papers", spoken: "papers ready", part: readiness.papers) { onOpen(.papers) }
            Reading(title: "Packed", spoken: "packed", part: readiness.packed) { onOpen(.packed) }
        }
    }

    private struct Reading: View {
        var title: String
        var spoken: String
        var part: Readiness.Part
        var action: () -> Void

        @Environment(\.palette) private var palette

        var body: some View {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 8) {
                    TickScale(share: part.total == 0 ? 0 : part.share)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(title).foregroundStyle(palette.text.color)
                        Spacer(minLength: 0)
                        Text(part.total == 0 ? "None" : (part.isDone ? "Done" : "\(part.done)/\(part.total)")).foregroundStyle(palette.textQuiet.color)
                    }
                    .textStyle(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(PressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(part.total == 0 ? "Nothing to be \(title == "Papers" ? "ready" : spoken) yet" : "\(part.done) of \(part.total) \(spoken)")
            .accessibilityAddTraits(.isButton)
        }
    }
}

/// The time where you are and the time at home.
private struct ClockRow: View {
    var clocks: [CityClock]

    @Environment(\.palette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            ForEach(clocks) { clock in
                VStack(alignment: .leading, spacing: 2) {
                    ClockLabel(time: clock.time, style: .title).foregroundStyle(palette.text.color)
                    Text(clock.city).textStyle(.caption).foregroundStyle(palette.text.color)
                    Text(clock.day).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// What the trip came to.
private struct TallyRow: View {
    var tallies: [Tally]

    @Environment(\.palette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            ForEach(tallies) { tally in
                VStack(alignment: .leading, spacing: 2) {
                    Text(tally.figure).textStyle(.title).foregroundStyle(palette.text.color).lineLimit(1).minimumScaleFactor(0.6)
                    Text(tally.caption).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct TodoList: View {
    var todos: [Todo]
    var onOpen: (Todo) -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Still to do").textStyle(.heading).foregroundStyle(palette.text.color).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
            ForEach(todos) { todo in LinkRow(icon: icon(todo.kind), title: todo.title, detail: todo.detail) { onOpen(todo) } }
        }
    }

    private func icon(_ kind: Todo.Kind) -> Icon {
        switch kind {
        case .booking: .reservation
        case .paper: .paper
        case .bags: .bag
        }
    }
}

#if DEBUG
#Preview("Now, dark") { PreviewStage(.now) }
#Preview("Now, light") { PreviewStage(.now, scheme: .light) }
#Preview("Now, loading, dark") { PreviewStage(.now, .loading) }
#Preview("Now, loading, light") { PreviewStage(.now, .loading, scheme: .light) }
#Preview("Now, empty, dark") { PreviewStage(.now, .empty) }
#Preview("Now, empty, light") { PreviewStage(.now, .empty, scheme: .light) }
#Preview("Now, error, dark") { PreviewStage(.now, .error) }
#Preview("Now, error, light") { PreviewStage(.now, .error, scheme: .light) }
#Preview("Now, ready, dark") { PreviewStage(.now, when: .ready) }
#Preview("Now, ready, light") { PreviewStage(.now, when: .ready, scheme: .light) }
#Preview("Now, during, dark") { PreviewStage(.now, when: .during) }
#Preview("Now, during, light") { PreviewStage(.now, when: .during, scheme: .light) }
#Preview("Now, after, dark") { PreviewStage(.now, when: .after) }
#Preview("Now, after, light") { PreviewStage(.now, when: .after, scheme: .light) }
#endif
