import SwiftUI

/// The writing itself, the question it answers, and any trouble keeping it.
struct ComposePage: View {
    let model: ComposeViewModel
    var isWriting: FocusState<Bool>.Binding
    @State private var isQuestionOpen = false
    @Shades private var shades
    @Environment(\.move) private var move
    @Environment(\.dynamicTypeSize) private var typeSize

    /// From the top of the page to the question, and what the pulled sheet lines its own up with.
    static let questionTop: CGFloat = 13

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let prompt = model.draft.prompt { question(prompt) }
            editor
            if model.keepFailure != nil || model.draftFailure != nil {
                Text(JournalFailure.unwritable.explanation)
                    .typeset(.caption)
                    .foregroundStyle(shades.strong)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.margin)
                    .padding(.vertical, Space.small)
            }
        }
    }

    /// At the largest type sizes the question would leave no room to answer it, so once writing starts it folds
    /// away to one word.
    @ViewBuilder
    private func question(_ prompt: String) -> some View {
        if typeSize.isAccessibilitySize, !isQuestionOpen, isWriting.wrappedValue || !model.draft.text.isEmpty {
            Button("Question") { move(Motion.settle) { isQuestionOpen = true } }
                .buttonStyle(TextButtonStyle(isQuiet: true))
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.leading, Space.margin)
                .accessibilityHint("Shows the question this page answers")
        } else {
            HStack(alignment: .top, spacing: 0) {
                Text(prompt)
                    .typeset(.aside)
                    .foregroundStyle(shades.soft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Self.questionTop)
                Spacer(minLength: Space.small)
                IconButton(glyph: .close, label: "Remove the question", size: 18, action: model.dropPrompt)
                    .opacity(0.6)
            }
            .padding(.leading, Space.margin)
            .padding(.trailing, Space.small)
            .padding(.bottom, Space.snug)
            .onChange(of: model.draft.text) { isQuestionOpen = false }
        }
    }

    private var editor: some View {
        TextEditor(text: Binding(get: { model.draft.text }, set: { model.write($0) }))
            .typeset(.page)
            .foregroundStyle(shades.strong)
            .tint(shades.strong)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .focused(isWriting)
            .frame(minHeight: 90, maxHeight: .infinity)
            .background(alignment: .topLeading) {
                if model.draft.text.isEmpty {
                    Text("Start anywhere")
                        .typeset(.page)
                        .foregroundStyle(shades.soft)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            // Longer pages slip under the row below rather than being cut off by it.
            .mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28)
                }
            }
            // The editor insets its own text by 5. This lines it up with everything else.
            .padding(.horizontal, Space.margin - 5)
            .accessibilityLabel("Page")
    }
}

/// The two things a page needs besides words, and the room left when it starts to matter.
struct ComposeTools: View {
    let model: ComposeViewModel
    let tray: ComposeTray?
    let open: (ComposeTray) -> Void
    @Shades private var shades

    var body: some View {
        HStack(spacing: 0) {
            Button { open(.mood) } label: {
                HStack(spacing: 2) {
                    if tray != .mood {
                        GlassDrop(
                            poise: model.draft.mood.map(GlassDrop.mood) ?? .waiting, size: 74, place: MapPoint(x: 0.5, y: 0.9), isLive: false
                        )
                        .padding(-10)
                        .transition(.haze)
                    }
                    // With the tray open the names are in it.
                    Text(tray == .mood ? "How does it feel?" : model.draft.mood?.name ?? "How does it feel?")
                        .typeset(.aside)
                        .foregroundStyle(shades.strong)
                        .transition(.haze)
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(FadeButtonStyle())
            .accessibilityLabel("Mood")
            .accessibilityValue(model.draft.mood?.name ?? "Not chosen")
            Spacer(minLength: Space.small)
            if let notice = model.draft.room.notice {
                Text(notice)
                    .typeset(.caption)
                    .monospacedDigit()
                    .foregroundStyle(shades.strong)
                    .contentTransition(.numericText())
                    .padding(.trailing, Space.small)
            }
            Button { open(.tags) } label: {
                HStack(spacing: 6) {
                    Icon(.tag, size: 22)
                    if !model.draft.tags.isEmpty { Text(tagSummary).typeset(.label).lineLimit(1) }
                }
                .foregroundStyle(shades.strong)
                .frame(minWidth: 44, minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(FadeButtonStyle())
            .accessibilityLabel("Tags")
            .accessibilityValue(model.draft.tags.isEmpty ? "None" : model.draft.tags.formatted())
        }
        .animation(Motion.quick, value: tray)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.leading, tray == .mood ? Space.margin : Space.regular)
        .padding(.trailing, Space.margin - 8)
    }

    private var tagSummary: String {
        model.draft.tags.count > 2 ? "\(model.draft.tags.count) tags" : model.draft.tags.joined(separator: ", ")
    }
}

/// Tags already in the journal, and a line for a new one.
struct TagTray: View {
    let model: ComposeViewModel
    @State private var newTag = ""
    @Shades private var shades

    var body: some View {
        VStack(alignment: .leading, spacing: Space.snug) {
            LineField(glyph: .plus, placeholder: "Add a tag", text: $newTag, submitLabel: .done) {
                model.addTag(newTag)
                newTag = ""
            }
            ScrollView {
                WordFlow {
                    ForEach(offered, id: \.self) { tag in
                        TagWord(tag: tag, isChosen: model.draft.tags.contains(tag)) { model.toggleTag(tag) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, Space.margin)
    }

    /// Everything already in use, plus any made up for this page.
    private var offered: [String] { model.knownTags + model.draft.tags.filter { !model.knownTags.contains($0) } }
}
