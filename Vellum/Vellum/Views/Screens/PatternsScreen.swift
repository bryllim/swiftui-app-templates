import SwiftUI

/// The month as a woven band of light, and one plain sentence about it. Drawing a finger along the band reads it a
/// day at a time.
struct PatternsScreen: View {
    let model: PatternsViewModel
    let light: (MoodBlend, Double) -> Void
    /// Asks whether to leave a damaged journal behind.
    let startOver: () -> Void

    /// The day under the finger, counting from 0.
    @State private var day: Int?
    @Shades private var shades
    @Environment(\.move) private var move
    @Environment(\.dynamicTypeSize) private var typeSize

    init(
        model: PatternsViewModel, day: Int? = nil,
        light: @escaping (MoodBlend, Double) -> Void = { _, _ in }, startOver: @escaping () -> Void = {}
    ) {
        self.model = model
        self.light = light
        self.startOver = startOver
        _day = State(initialValue: day)
    }

    /// Shorter on a short screen, so the sentence stays above the writing button.
    @State private var bandHeight: CGFloat = 268
    /// The row of dates under the band.
    private static let datesHeight: CGFloat = 26

    private struct Lit: Equatable { var mood: Mood; var presence: Double }

    private var lit: Lit {
        switch model.state {
        case .loading: Lit(mood: .clear, presence: 0.6)
        case .empty: Lit(mood: .calm, presence: 0.85)
        case .failed: Lit(mood: .clear, presence: 0.35)
        case .loaded(let content): Lit(mood: content.month.prevailing ?? .clear, presence: 0.7)
        }
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading: loading
            case .empty:
                MessageOverBar(message: StateMessage(
                    poise: .waiting, sky: MoodBlend(.calm), title: "No patterns yet",
                    message: "After a few pages, a month of light will gather here."))
            case .failed(let failure):
                MessageOverBar(message: StateMessage(failure: failure, retry: model.load, startOver: startOver))
            case .loaded(let content): loaded(content)
            }
        }
        .onChange(of: model.month) { day = nil }
        .onChange(of: lit, initial: true) { _, lit in light(MoodBlend(lit.mood), lit.presence) }
    }

    /// Laid out by the same code as the real thing, so that nothing moves when it arrives.
    private var loading: some View {
        column {
            heading
            ZStack(alignment: .topLeading) {
                WaitingBand(dayCount: model.month.length, margin: Space.margin).frame(height: bandHeight)
                GeometryReader { proxy in
                    dates(Loom(weave: Weave(restingFor: model.month.length), size: proxy.size, margin: Space.margin))
                }
            }
            .frame(height: bandHeight + Self.datesHeight)
            .padding(.top, Space.regular)
            // The sentence usually takes a third line in very large type.
            words { PlaceholderLines(typeSize.isAccessibilitySize ? [0.94, 0.86, 0.50] : [0.94, 0.62], .headline) }
            WordFlow {
                // Only the widths matter. They are what tags usually come to.
                ForEach(["work", "home", "sleep", "walking", "food", "friends"], id: \.self) { tag in
                    Text(tag).typeset(.label).waiting(true, .label).padding(.vertical, 3).frame(minWidth: 44, minHeight: 44, alignment: .leading)
                }
            }
            .modifier(TagsPlace())
        }
        .scrollDisabled(true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading the month")
    }

    private func loaded(_ content: PatternsContent) -> some View {
        column {
            heading
            band(content)
            words { sentence(content) }
            if !content.company.tags.isEmpty { tags(content) }
        }
    }

    private func words(@ViewBuilder _ words: () -> some View) -> some View {
        words()
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
            .padding(.horizontal, Space.margin)
            .padding(.top, Space.roomy)
    }

    private func column(@ViewBuilder _ rows: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0, content: rows)
                .padding(.bottom, WritingBar.height + Space.regular)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .mask {
            VStack(spacing: 0) {
                Rectangle().ignoresSafeArea()
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Space.wide)
                Color.clear.frame(height: WritingBar.height - Space.small)
            }
        }
        .background {
            GeometryReader { proxy in
                Color.clear.onChange(of: proxy.size.height, initial: true) { _, height in bandHeight = min(268, max(170, height * 0.35)) }
            }
        }
    }

    private var heading: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(model.month.year == model.today.year ? DayText.month(model.month) : DayText.monthAndYear(model.month))
                .typeset(.display)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(shades.strong)
                .waiting(model.state.isLoading, .display)
                .id(model.month)
                .transition(.haze)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.small)
            Group {
                turn(.left, "Earlier month", by: -1, isPossible: model.canGoBack)
                turn(.right, "Later month", by: 1, isPossible: model.canGoForward)
            }
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 14 }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .padding(.leading, Space.margin)
        .padding(.trailing, Space.regular)
        .padding(.top, Space.small)
    }

    private func turn(_ glyph: Glyph, _ label: String, by months: Int, isPossible: Bool) -> some View {
        IconButton(glyph: glyph, label: label) { move(Motion.settle) { model.turn(by: months) } }
            .disabled(!isPossible)
            .opacity(isPossible ? 1 : 0.25)
    }

    // MARK: The band

    private func band(_ content: PatternsContent) -> some View {
        GeometryReader { proxy in
            let loom = Loom(weave: content.weave, size: CGSize(width: proxy.size.width, height: bandHeight), margin: Space.margin)
            ZStack(alignment: .topLeading) {
                WovenBand(weave: content.weave, margin: Space.margin)
                    .equatable()
                    .id(content.weave)
                    .transition(.opacity)
                    .frame(height: bandHeight)
                if let day { marker(day, content, loom) }
                dates(loom)
            }
            .contentShape(Rectangle())
            .onSidewaysDrag { drag in day = loom.day(at: drag.location.x) } ended: { _ in move(Motion.settle) { day = nil } }
        }
        .frame(height: bandHeight + Self.datesHeight)
        .padding(.top, Space.regular)
        .sensoryFeedback(.selection, trigger: day) { _, new in new != nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The month, day by day")
        .accessibilityValue(day.map { spoken(content.month.days[$0]) } ?? content.month.summary)
        .accessibilityAdjustableAction { direction in
            let last = content.month.days.count - 1
            day = min(last, max(0, (day ?? (direction == .increment ? -1 : last + 1)) + (direction == .increment ? 1 : -1)))
        }
    }

    private func dates(_ loom: Loom) -> some View {
        ForEach([1, 8, 15, 22, 29].filter { $0 <= loom.weave.dayCount }, id: \.self) { date in
            Text("\(date)")
                .typeset(.caption)
                .foregroundStyle(shades.soft)
                .waiting(model.state.isLoading, .caption)
                .opacity(day.map { abs(Double($0 + 1 - date)) < 3 ? 0 : 1 } ?? 1)
                .position(x: loom.x(of: Double(date - 1)), y: bandHeight + 14)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// A line through the day under the finger, and the glass of its mood on the thread that's lit.
    @ViewBuilder
    private func marker(_ day: Int, _ content: PatternsContent, _ loom: Loom) -> some View {
        let page = content.month.days[day], x = loom.x(of: Double(day))
        Rectangle().fill(shades.strong.opacity(0.5)).frame(width: 1, height: bandHeight).offset(x: x - 0.5)
        if let mood = page.mood {
            GlassDrop(poise: GlassDrop.mood(mood), size: 74, place: MapPoint(x: x / loom.size.width, y: 0.4), isLive: false)
                .position(x: x, y: loom.place(mood.index, day: Double(day)).y)
        }
        Text("\(day + 1)")
            .typeset(.label)
            .foregroundStyle(shades.strong)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .position(x: x, y: bandHeight + 13)
    }

    // MARK: Words

    @ViewBuilder
    private func sentence(_ content: PatternsContent) -> some View {
        if let day {
            let page = content.month.days[day]
            VStack(alignment: .leading, spacing: Space.hair) {
                Text(page.mood.map { "\(DayText.full(page.day)), \($0.name.lowercased())" } ?? DayText.full(page.day))
                    .typeset(.caption)
                    .foregroundStyle(shades.soft)
                Text(page.entries.first.map { Excerpt($0.text, matches: []).text } ?? "Nothing written")
                    .typeset(.line)
                    .foregroundStyle(page.mood == nil ? shades.soft : shades.strong)
            }
            .transition(.haze)
        } else {
            Text(model.remark)
                .typeset(.headline)
                .foregroundStyle(shades.strong)
                .fixedSize(horizontal: false, vertical: true)
                .id(model.remark)
                .transition(.haze)
        }
    }

    /// Looking at one tag leaves only its own days lit.
    private func tags(_ content: PatternsContent) -> some View {
        WordFlow {
            ForEach(content.company.tags, id: \.tag) { item in
                TagWord(tag: item.tag, isChosen: model.tag == item.tag) { move(Motion.settle) { model.look(at: item.tag) } }
            }
        }
        .modifier(TagsPlace())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tags this month")
    }

    private func spoken(_ page: DayPages) -> String {
        guard let mood = page.mood, let entry = page.entries.first else { return "\(DayText.full(page.day)). Nothing written" }
        return "\(DayText.full(page.day)). \(mood.name). \(entry.text)"
    }
}

private struct TagsPlace: ViewModifier {
    func body(content: Content) -> some View { content.padding(.horizontal, Space.margin).padding(.top, Space.small) }
}

@MainActor
private func sample(_ repository: MockJournalRepository, day: Int? = nil) -> some View {
    let model = PatternsViewModel(repository: repository)
    return PatternsScreen(model: model, day: day)
        .task { await model.load() }
        .background { AuraView(blend: MoodBlend(.calm), presence: 0.7) }
}

#Preview("Populated") { sample(PreviewJournal.repository()) }
#Preview("Reading a day") { sample(PreviewJournal.repository(), day: 0) }
#Preview("Empty") { sample(PreviewJournal.empty()) }
#Preview("Loading") { sample(PreviewJournal.repository(.stalled)) }
#Preview("Error") { sample(PreviewJournal.repository(.failingReads(1))) }
