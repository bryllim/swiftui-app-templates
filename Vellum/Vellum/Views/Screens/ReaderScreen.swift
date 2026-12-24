import SwiftUI

/// A page set to be read, full size, with the rest of the journal to either side of it.
struct ReaderScreen: View {
    @State private var model: ReaderViewModel
    private let root: RootViewModel
    @Shades private var shades
    @Environment(\.move) private var move
    @Environment(\.dynamicTypeSize) private var typeSize

    init(model: ReaderViewModel, root: RootViewModel) {
        _model = State(initialValue: model)
        self.root = root
    }

    private var blend: MoodBlend { MoodBlend(model.entry?.mood ?? .clear) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                IconButton(glyph: .down, label: "Close", action: root.closeOverlay)
                Spacer()
                if let entry = model.entry {
                    IconButton(glyph: .bin, label: "Delete", size: 22) { Task { await root.delete(entry) } }
                    IconButton(glyph: .write, label: "Edit", size: 22) { root.edit(entry) }
                }
            }
            .padding(.horizontal, Space.regular)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            switch model.state {
            case .loading:
                PlaceholderLines([0.94, 0.86, 0.90, 0.40], .headline)
                    .padding(.horizontal, Space.margin)
                    .padding(.top, 96)
                Spacer(minLength: 0)
            case .empty:
                message(StateMessage(poise: .waiting, title: "This page is gone", message: JournalFailure.missing.explanation, actionTitle: "Close", action: root.closeOverlay))
            case .failed(let failure):
                message(StateMessage(poise: .dimmed, title: "This page won’t open", message: failure.explanation, actionTitle: "Try again") {
                    Task { await model.load() }
                })
            case .loaded(let entries):
                pages(entries)
                foot
            }
        }
        .background { AuraView(blend: blend, presence: model.state.failure == nil ? 1 : 0.35) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, root.closeOverlay)
        .task { await model.follow() }
    }

    private func message(_ message: StateMessage) -> some View {
        ViewThatFits(in: .vertical) {
            message.frame(maxHeight: .infinity)
            ScrollView { message.padding(.vertical, Space.wide) }
        }
    }

    private func pages(_ entries: [Entry]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(entries) { entry in
                    ReaderPage(entry: entry, today: model.today, timeZone: model.timeZone)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .scrollTransition(.interactive, axis: .horizontal) { page, phase in
                            // A page leaving loses its focus before it reaches the side.
                            page.opacity(1 - abs(phase.value) * 0.9).blur(radius: abs(phase.value) * 7)
                        }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $model.current)
        .scrollIndicators(.hidden)
        .mask {
            VStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Space.wide)
            }
        }
    }

    /// The mood of the page as glass, which changes shape as pages turn.
    private var foot: some View {
        HStack(spacing: 0) {
            turn(.left, "Earlier page", by: -1, isPossible: model.canGoBack)
            Spacer(minLength: 0)
            if let mood = model.entry?.mood {
                VStack(spacing: -10) {
                    GlassDrop(poise: GlassDrop.mood(mood), size: typeSize.isAccessibilitySize ? 100 : 148, place: MapPoint(x: 0.5, y: 0.86), isTouchable: true)
                        .padding(-14)
                    Text(mood.name)
                        .typeset(.aside)
                        .foregroundStyle(shades.strong)
                        .id(mood)
                        .transition(.haze)
                }
                .animation(Motion.settle, value: mood)
            }
            Spacer(minLength: 0)
            turn(.right, "Later page", by: 1, isPossible: model.canGoForward)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Space.regular)
        .padding(.bottom, Space.small)
    }

    private func turn(_ glyph: Glyph, _ label: String, by count: Int, isPossible: Bool) -> some View {
        IconButton(glyph: glyph, label: label) { move(Motion.settle) { model.turn(by: count) } }
            .disabled(!isPossible)
            .opacity(isPossible ? 1 : 0.25)
    }
}

/// The writing, as large as its length allows.
private struct ReaderPage: View {
    let entry: Entry
    let today: LocalDay
    let timeZone: TimeZone
    @Shades private var shades
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(when).typeset(.caption).foregroundStyle(shades.soft)
                    if let prompt = entry.prompt {
                        Text(prompt).typeset(.aside).foregroundStyle(shades.soft).padding(.top, Space.snug)
                    }
                    Text(entry.text)
                        .typeset(style)
                        .foregroundStyle(shades.strong)
                        .textSelection(.enabled)
                        .padding(.top, Space.regular)
                    if !entry.tags.isEmpty {
                        Text(entry.tags.joined(separator: ", ")).typeset(.body).foregroundStyle(shades.soft).padding(.top, Space.roomy)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.margin)
                // Set a little above the middle, where the eye takes a short text to be centred.
                .padding(.bottom, Space.wide * 2)
                .frame(minHeight: proxy.size.height, alignment: isShort ? .center : .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .accessibilityElement(children: .combine)
    }

    private var isShort: Bool { entry.text.count < 420 && !typeSize.isAccessibilitySize }

    private var style: TypeStyle {
        switch entry.text.count {
        case ..<44: .display
        case ..<190: .headline
        default: .page
        }
    }

    private var when: String {
        var words = "\(DayText.relative(entry.day, to: today)), \(DayText.time(entry))"
        if let place = DayText.elsewhere(entry, from: timeZone) { words += ", \(place)" }
        return words
    }
}

@MainActor
private func sample(_ repository: MockJournalRepository) -> some View {
    ReaderScreen(
        model: ReaderViewModel(scope: .entry(PreviewJournal.entries.first?.id ?? UUID()), repository: repository),
        root: RootViewModel(repository: repository)
    )
}

#Preview("Populated") { sample(PreviewJournal.repository()) }
#Preview("Empty") { sample(PreviewJournal.empty()) }
#Preview("Loading") { sample(PreviewJournal.repository(.stalled)) }
#Preview("Error") { sample(PreviewJournal.repository(.failingReads(1))) }
