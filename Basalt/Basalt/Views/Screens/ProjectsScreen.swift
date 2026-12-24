import SwiftUI

/// What there is to work on, each with its own stone and a daily aim.
struct ProjectsScreen: View {
    var model: ProjectsViewModel
    var router: Router
    var pebble: Pebble

    @Environment(\.palette) private var palette

    var body: some View {
        SandPage(router: router, pebble: pebble) {
            LoadingStage(isLoading: isLoading) {
                list(.outline)
            } content: {
                switch model.state {
                case .loading: Color.clear
                case .empty:
                    StateMessage(title: "What will you work on?", message: "Each project gets a stone of its own.", actionTitle: "New project", action: create)
                case .failed(let failure):
                    StateMessage(failure: failure, retry: model.retry) { router.sheet = .startOver }
                case .loaded(let content):
                    list(content)
                }
            }
        }
        .task { await model.observe() }
    }

    private var isLoading: Bool { if case .loading = model.state { true } else { false } }

    private func create() { router.sheet = .project(.create) }

    private func list(_ content: ProjectsContent) -> some View {
        ScrollPage(title: Place.projects.title) {
            if content.open.isEmpty {
                Text("Everything is archived.").textStyle(.body).foregroundStyle(palette.textQuiet.color).layOnSand(palette).padding(.vertical, 14)
            }
            ForEach(content.open) { line in
                SandLine()
                Button { router.sheet = .project(.edit(line.id)) } label: {
                    ProjectRow(name: line.project.name, detail: Wording.aim(minutes: line.minutesToday, aim: line.project.dailyAim), pebble: line.project.stone)
                }
                .buttonStyle(PressStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(line.project.name)
                .accessibilityValue(Wording.spokenAim(minutes: line.minutesToday, aim: line.project.dailyAim))
                .accessibilityHint("Opens it to change")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { router.sheet = .project(.edit(line.id)) }
            }
            SandLine()
            Button("New project", action: create).buttonStyle(PrimaryButtonStyle()).padding(.top, Metrics.large).frame(maxWidth: .infinity)
            if !content.archived.isEmpty { archive(content.archived) }
        }
    }

    private func archive(_ projects: [Project]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Archived").textStyle(.title).foregroundStyle(palette.text.color).layOnSand(palette)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 44).padding(.bottom, 10)
            ForEach(projects) { project in
                SandLine()
                HStack(spacing: Metrics.small) {
                    ProjectRow(name: project.name, detail: nil, pebble: project.stone, mood: .settled)
                    Button("Bring back") { Task { await model.bringBack(project) } }.buttonStyle(TextButtonStyle()).layOnSand(palette)
                        .padding(.trailing, -Metrics.medium)
                        .accessibilityLabel("Bring back \(project.name)")
                }
            }
        }
    }
}

private extension ProjectsContent {
    static let outline = ProjectsContent(open: SampleGarden.projects.map { ProjectLine(project: $0, minutesToday: 25) }, archived: [])
}

#if DEBUG
#Preview("Projects, dark") { PreviewStage(.loaded, arguments: ["-screen", "projects"]) { RootView(app: $0) } }
#Preview("Projects, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-screen", "projects"]) { RootView(app: $0) } }
#Preview("Projects, loading, dark") { PreviewStage(.loading, arguments: ["-screen", "projects"]) { RootView(app: $0) } }
#Preview("Projects, loading, light") { PreviewStage(.loading, scheme: .light, arguments: ["-screen", "projects"]) { RootView(app: $0) } }
#Preview("Projects, empty, dark") { PreviewStage(.empty, arguments: ["-screen", "projects"]) { RootView(app: $0) } }
#Preview("Projects, empty, light") { PreviewStage(.empty, scheme: .light, arguments: ["-screen", "projects"]) { RootView(app: $0) } }
#Preview("Projects, error, dark") { PreviewStage(.error, arguments: ["-screen", "projects"]) { RootView(app: $0) } }
#Preview("Projects, error, light") { PreviewStage(.error, scheme: .light, arguments: ["-screen", "projects"]) { RootView(app: $0) } }
#endif
