import SwiftUI

/// One session from the garden, to read or put right.
struct SessionSheet: View {
    @State var model: SessionViewModel
    var onDismissed: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        BottomSheet(title: title, subtitle: subtitle, onDismissed: onDismissed) {
            LoadingStage(isLoading: isLoading) {
                SessionFields(model: model, content: .outline)
            } content: {
                switch model.state {
                case .loading: Color.clear.frame(height: 1)
                case .empty: SheetMessage(mood: .settled, title: "It isn't here any more", message: "The session has been deleted.", actionTitle: "Close")
                case .failed(let failure):
                    SheetMessage(mood: .cracked, title: failure.title, message: failure.message, actionTitle: "Try again") { await model.retry() }
                case .loaded(let content): SessionFields(model: model, content: content)
                }
            }
        } footer: {
            if model.state.value != nil || isLoading {
                SheetFooter(title: "Save", isReady: model.isChanged && !model.isSaving) { await model.save() }
            }
        }
        .task { await model.load() }
    }

    private var isLoading: Bool { if case .loading = model.state { true } else { false } }

    private var title: String { model.state.value?.project.name ?? "Session" }

    /// When it was, which moves with the length.
    private var subtitle: String {
        guard let session = model.draft else { return " " }
        let zone = model.time.timeZone, ledger = Ledger(sessions: [], timeZone: zone)
        let day = Wording.day(ledger.day(of: session.startedAt), today: ledger.day(of: model.time.now))
        return "\(day), \(Wording.time(session.startedAt, timeZone: zone)) to \(Wording.time(session.endedAt, timeZone: zone))\(session.isFull ? "" : ", ended early")"
    }
}

private struct SessionFields: View {
    @Bindable var model: SessionViewModel
    var content: SessionContent

    @Environment(\.palette) private var palette
    @Environment(\.dismissSheet) private var dismiss

    private var project: Project { content.projects.first { $0.id == model.projectID } ?? content.project }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SandTray(height: 190) { width in
                [GardenLayout.single(project.stone, minutes: model.minutes, centre: CGPoint(x: width / 2, y: 95), scale: Self.scale(model.minutes))]
            } content: { width in
                StoneView(pebble: project.stone, mood: isFull ? .awake : .settled, radius: GardenLayout.radius(minutes: model.minutes) * Self.scale(model.minutes))
                    .position(x: width / 2, y: 95)
            }
            .accessibilityHidden(true)
            NumberRow(title: "Length", values: model.lengths, value: $model.minutes, words: Wording.duration, spoken: Wording.spokenDuration)
            if content.projects.count > 1 {
                WrapLayout {
                    ForEach(content.projects) { option in
                        let isSelected = option.id == project.id
                        Button { model.projectID = option.id } label: {
                            Text(option.name).textStyle(.body).foregroundStyle(isSelected ? palette.text.color : palette.textQuiet.color)
                                .chosen(isSelected)
                                .frame(minHeight: Metrics.target)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.top, 4)
            }
            LineField(prompt: "Add a note", text: $model.note, isMultiline: true, label: "Note").padding(.top, Metrics.small)
            Button("Delete session") {
                Task { if await model.delete() { dismiss() } }
            }
            .buttonStyle(TextButtonStyle())
            .padding(.leading, -Metrics.medium)
            .padding(.top, 6)
        }
    }

    private var isFull: Bool { Double(model.minutes) * 60 >= content.session.planned }

    /// Long sessions are drawn smaller, so the last ring stays inside the tray.
    private static func scale(_ minutes: Int) -> CGFloat { minutes > 60 ? 0.95 : minutes > 35 ? 1.2 : 1.6 }
}

/// Only the note, for the moment a session ends.
struct NoteSheet: View {
    @State var model: SessionViewModel
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Note", onDismissed: onDismissed) {
            LoadingStage(isLoading: isLoading) {
                LineField(prompt: "What did you get done?", text: .constant(""), isMultiline: true, label: "Note")
            } content: {
                switch model.state {
                case .loading: Color.clear.frame(height: 1)
                case .empty: SheetMessage(mood: .settled, title: "It isn't here any more", message: "The session has been deleted.", actionTitle: "Close")
                case .failed(let failure):
                    SheetMessage(mood: .cracked, title: failure.title, message: failure.message, actionTitle: "Try again") { await model.retry() }
                case .loaded: NoteField(model: model)
                }
            }
        } footer: {
            if model.state.value != nil || isLoading {
                SheetFooter(title: "Save", isReady: model.isChanged && !model.isSaving) { await model.save() }
            }
        }
        .task { await model.load() }
    }

    private var isLoading: Bool { if case .loading = model.state { true } else { false } }
}

private struct NoteField: View {
    @Bindable var model: SessionViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        LineField(prompt: "What did you get done?", text: $model.note, isMultiline: true, label: "Note")
            .focused($isFocused)
            .onAppear { isFocused = true }
    }
}

private extension SessionContent {
    static let outline: SessionContent = {
        let start = Date(timeIntervalSince1970: 0), project = SampleGarden.projects[0]
        return SessionContent(session: Session(projectID: project.id, startedAt: start, endedAt: start + 1_500, focused: 1_500, planned: 1_500),
                              project: project, projects: SampleGarden.projects)
    }()
}

#if DEBUG
#Preview("Session, dark") { PreviewStage(.loaded, arguments: ["-screen", "session"]) { RootView(app: $0) } }
#Preview("Session, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-screen", "session"]) { RootView(app: $0) } }
#Preview("Session, loading, dark") { PreviewStage(.loading, arguments: ["-screen", "session"]) { RootView(app: $0) } }
#Preview("Session, loading, light") { PreviewStage(.loading, scheme: .light, arguments: ["-screen", "session"]) { RootView(app: $0) } }
#Preview("Session, empty, dark") { PreviewStage(.empty, arguments: ["-screen", "session"]) { RootView(app: $0) } }
#Preview("Session, empty, light") { PreviewStage(.empty, scheme: .light, arguments: ["-screen", "session"]) { RootView(app: $0) } }
#Preview("Session, error, dark") { PreviewStage(.error, arguments: ["-screen", "session"]) { RootView(app: $0) } }
#Preview("Session, error, light") { PreviewStage(.error, scheme: .light, arguments: ["-screen", "session"]) { RootView(app: $0) } }
#Preview("Note, dark") { PreviewStage(.loaded, arguments: ["-screen", "note"]) { RootView(app: $0) } }
#Preview("Note, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-screen", "note"]) { RootView(app: $0) } }
#Preview("Note, loading, dark") { PreviewStage(.loading, arguments: ["-screen", "note"]) { RootView(app: $0) } }
#Preview("Note, loading, light") { PreviewStage(.loading, scheme: .light, arguments: ["-screen", "note"]) { RootView(app: $0) } }
#Preview("Note, empty, dark") { PreviewStage(.empty, arguments: ["-screen", "note"]) { RootView(app: $0) } }
#Preview("Note, empty, light") { PreviewStage(.empty, scheme: .light, arguments: ["-screen", "note"]) { RootView(app: $0) } }
#Preview("Note, error, dark") { PreviewStage(.error, arguments: ["-screen", "note"]) { RootView(app: $0) } }
#Preview("Note, error, light") { PreviewStage(.error, scheme: .light, arguments: ["-screen", "note"]) { RootView(app: $0) } }
#endif
