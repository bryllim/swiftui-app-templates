import SwiftUI

/// Every page, newest first, narrowed by a word, a mood or a tag. The words found are underlined.
struct SearchScreen: View {
    let model: SearchViewModel
    let root: RootViewModel
    @Shades private var shades
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Moods being looked for tint the light. With none chosen it stays clear.
    private var blend: MoodBlend {
        let moods = model.filter.moods
        guard !moods.isEmpty else { return MoodBlend(.clear) }
        return MoodBlend(shares: Mood.allCases.map { moods.contains($0) ? 1 / Double(moods.count) : 0 })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.regular) {
                LineField(glyph: .search, placeholder: "Search pages", text: Binding(get: { model.filter.query }, set: { model.search($0) }))
                Button("Done", action: root.closeOverlay).buttonStyle(TextButtonStyle())
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .padding(.horizontal, Space.margin)
            .padding(.top, Space.hair)
            content
        }
        .background { AuraView(blend: blend, presence: model.state.failure == nil ? 1 : 0.35) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, root.closeOverlay)
        .task { await model.follow() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            VStack(spacing: Space.wide) {
                ForEach(0..<4, id: \.self) { _ in PlaceholderLines([0.94, 0.62], .line) }
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, Space.wide)
            Spacer(minLength: 0)
        case .empty:
            message(StateMessage(poise: .waiting, title: "Nothing to search yet", message: "Pages you keep can be found here by any word in them."))
        case .failed(let failure):
            message(StateMessage(poise: .dimmed, title: "Your journal won’t open", message: failure.explanation, actionTitle: "Try again") {
                Task { await model.load() }
            })
        case .loaded(let results):
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if model.filter.query.isEmpty { ways }
                    if results.isEmpty { nothing } else {
                        Text(heading(results.count)).typeset(.caption).foregroundStyle(shades.soft)
                            .padding(.top, Space.regular)
                            .contentTransition(.numericText())
                        ForEach(results, content: row)
                    }
                }
                .padding(.horizontal, Space.margin)
                .padding(.bottom, Space.wide)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Space.regular)
                    Rectangle()
                }
                .ignoresSafeArea()
            }
        }
    }

    private func message(_ message: StateMessage) -> some View {
        ViewThatFits(in: .vertical) {
            message.frame(maxHeight: .infinity)
            ScrollView { message.padding(.vertical, Space.wide) }
        }
    }

    // MARK: Ways in

    private var ways: some View {
        VStack(alignment: .leading, spacing: Space.small) {
            // One row while the names fit under the glass, then as many rows as they need.
            let row = typeSize > .xxLarge ? AnyLayout(WordFlow(spacing: Space.snug)) : AnyLayout(HStackLayout(spacing: 0))
            row {
                ForEach(model.moods) { mood in
                    let isChosen = model.filter.moods.contains(mood)
                    Button { model.toggle(mood) } label: {
                        VStack(spacing: -4) {
                            GlassDrop(poise: GlassDrop.mood(mood), size: 64, place: MapPoint(x: 0.5, y: 0.2), isLive: false)
                            Text(mood.name)
                                .typeset(.caption)
                                .foregroundStyle(isChosen ? shades.strong : shades.soft)
                                .overlay(alignment: .bottom) { Capsule().fill(isChosen ? shades.strong : .clear).frame(height: 1.5).offset(y: 3) }
                        }
                        .opacity(model.filter.moods.isEmpty || isChosen ? 1 : 0.55)
                        .fixedSize()
                        .frame(minWidth: 52, maxWidth: typeSize > .xxLarge ? nil : .infinity)
                        .padding(.bottom, Space.small)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(FadeButtonStyle())
                    .accessibilityLabel(mood.name)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
            .padding(.horizontal, -8)
            WordFlow {
                ForEach(model.tags.prefix(8), id: \.self) { tag in
                    TagWord(tag: tag, isChosen: model.filter.tag == tag) { model.toggle(tag: tag) }
                }
            }
        }
        .animation(Motion.quick, value: model.filter)
        .padding(.top, Space.small)
    }

    private func heading(_ count: Int) -> String {
        guard model.filter.isActive else { return "Recent" }
        return count == 1 ? "1 page" : "\(count) pages"
    }

    private var nothing: some View {
        VStack(spacing: Space.small) {
            StateMessage(
                poise: .waiting, title: "Nothing found", message: "No page has all of that in it.", actionTitle: "Clear the search",
                action: model.clearFilter
            )
        }
        .padding(.horizontal, -Space.margin)
        .padding(.top, model.filter.query.isEmpty ? 0 : Space.wide)
    }

    // MARK: Results

    private func row(_ result: SearchResult) -> some View {
        Button { root.read(.entry(result.entry.id)) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(DayText.relative(result.entry.day, to: model.today)), \(result.entry.mood.name.lowercased())")
                    .typeset(.caption)
                    .foregroundStyle(shades.soft)
                Text(underlined(result)).typeset(.line).foregroundStyle(shades.strong)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Space.regular + 2)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(shades.hairline).frame(height: 1) }
        }
        .buttonStyle(FadeButtonStyle())
        .accessibilityLabel(Spoken.sentences(DayText.full(result.entry.day), result.entry.mood.name, result.entry.text))
        .accessibilityActions {
            Button("Edit") { root.edit(result.entry) }
            Button("Delete") { Task { await root.delete(result.entry) } }
        }
    }

    /// The line under a match is in the light of the page's own mood.
    private func underlined(_ result: SearchResult) -> AttributedString {
        let light = scheme == .dark ? MoodLight.dark(result.entry.mood).horizon : MoodLight.light(result.entry.mood).near
        var text = AttributedString(result.excerpt.text)
        for match in result.excerpt.matches {
            if let range = Range(match, in: text) { text[range].underlineStyle = Text.LineStyle(pattern: .solid, color: light.color) }
        }
        return text
    }
}

@MainActor
private func sample(_ repository: MockJournalRepository, query: String = "") -> some View {
    let model = SearchViewModel(repository: repository)
    return SearchScreen(model: model, root: RootViewModel(repository: repository)).task {
        await model.load()
        model.search(query)
    }
}

#Preview("Populated") { sample(PreviewJournal.repository()) }
#Preview("Matches") { sample(PreviewJournal.repository(), query: "window") }
#Preview("Nothing found") { sample(PreviewJournal.repository(), query: "giraffe") }
#Preview("Empty") { sample(PreviewJournal.empty()) }
#Preview("Loading") { sample(PreviewJournal.repository(.stalled)) }
#Preview("Error") { sample(PreviewJournal.repository(.failingReads(1))) }
