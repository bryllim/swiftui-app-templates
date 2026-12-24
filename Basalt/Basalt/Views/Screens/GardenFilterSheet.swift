import SwiftUI

/// Narrows the garden to one project. Archived ones are here too, because their stones still are.
struct GardenFilterSheet: View {
    var model: GardenViewModel
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Show", onDismissed: onDismissed) {
            LoadingStage(isLoading: isLoading) {
                FilterRows(projects: SampleGarden.projects, chosen: nil) { _ in }
            } content: {
                if case .failed(let failure) = model.state {
                    SheetMessage(mood: .cracked, title: failure.title, message: failure.message, actionTitle: "Try again") { await model.retry() }
                } else if model.projects.isEmpty {
                    SheetMessage(mood: .settled, title: "No projects yet", message: "Once there are some, you can look at one at a time.", actionTitle: "Close")
                } else {
                    FilterRows(projects: model.projects, chosen: model.only) { id in Task { await model.show(only: id) } }
                }
            }
        }
    }

    private var isLoading: Bool { if case .loading = model.state { model.projects.isEmpty } else { false } }
}

private struct FilterRows: View {
    var projects: [Project]
    var chosen: Project.ID?
    var onChoose: (Project.ID?) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(nil, name: "All projects", pebble: nil)
            ForEach(projects) { project in
                SandLine()
                row(project.id, name: project.isArchived ? "\(project.name), archived" : project.name, pebble: project.stone)
            }
        }
    }

    private func row(_ id: Project.ID?, name: String, pebble: Pebble?) -> some View {
        Button {
            onChoose(id)
            dismiss()
        } label: {
            HStack {
                if let pebble {
                    ProjectRow(name: name, pebble: pebble, mood: id == chosen ? .working : .settled, isOnSand: false)
                } else {
                    Text(name).textStyle(.title).foregroundStyle(palette.text.color).padding(.vertical, 14)
                    Spacer(minLength: 0)
                }
                if id == chosen { IconView(.check).foregroundStyle(palette.text.color) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(id == chosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction {
            onChoose(id)
            dismiss()
        }
    }
}

#if DEBUG
#Preview("Filter, dark") { PreviewStage(.loaded, arguments: ["-screen", "filter"]) { RootView(app: $0) } }
#Preview("Filter, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-screen", "filter"]) { RootView(app: $0) } }
#Preview("Filter, loading, dark") { PreviewStage(.loading, arguments: ["-screen", "filter"]) { RootView(app: $0) } }
#Preview("Filter, loading, light") { PreviewStage(.loading, scheme: .light, arguments: ["-screen", "filter"]) { RootView(app: $0) } }
#Preview("Filter, empty, dark") { PreviewStage(.empty, arguments: ["-screen", "filter"]) { RootView(app: $0) } }
#Preview("Filter, empty, light") { PreviewStage(.empty, scheme: .light, arguments: ["-screen", "filter"]) { RootView(app: $0) } }
#Preview("Filter, error, dark") { PreviewStage(.error, arguments: ["-screen", "filter"]) { RootView(app: $0) } }
#Preview("Filter, error, light") { PreviewStage(.error, scheme: .light, arguments: ["-screen", "filter"]) { RootView(app: $0) } }
#endif
