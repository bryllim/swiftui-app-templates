import Relief
import SwiftUI

/// A new project, or changes to one: its name, its stone, and what it is meant to get each day.
struct ProjectSheet: View {
    @State var model: ProjectFormViewModel
    var onDismissed: () -> Void

    private var isNew: Bool { model.mode == .create }

    var body: some View {
        BottomSheet(title: isNew ? "New project" : "Project", onDismissed: onDismissed) {
            LoadingStage(isLoading: isLoading) {
                ProjectFields(model: model, isNew: isNew)
            } content: {
                switch model.state {
                case .loading: Color.clear.frame(height: 1)
                case .empty: SheetMessage(mood: .settled, title: "It isn't here any more", message: "The project could not be found.", actionTitle: "Close")
                case .failed(let failure):
                    SheetMessage(mood: .cracked, title: failure.title, message: failure.message, actionTitle: "Try again") { await model.retry() }
                case .loaded: ProjectFields(model: model, isNew: isNew)
                }
            }
        } footer: {
            if model.state.value != nil || isLoading {
                SheetFooter(title: isNew ? "Add" : "Save", isReady: !model.isSaving && !isLoading) { await model.save() }
            }
        }
        .task { await model.load() }
    }

    private var isLoading: Bool { if case .loading = model.state { true } else { false } }
}

private struct ProjectFields: View {
    @Bindable var model: ProjectFormViewModel
    var isNew: Bool

    @Environment(\.palette) private var palette
    @Environment(\.isOutlined) private var isOutlined
    @Environment(\.dismissSheet) private var dismiss
    @FocusState private var isNaming: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LineField(prompt: "Name", text: $model.name, style: .display, label: "Name")
                .focused($isNaming)
                .submitLabel(.done)
                .onSubmit { isNaming = false }
                .onAppear { if isNew, !isOutlined { isNaming = true } }
                .onChange(of: model.needsName) { _, isMissing in
                    guard isMissing else { return }
                    isNaming = true
                    AccessibilityNotification.Announcement("It needs a name").post()
                }
            if model.needsName {
                Text("It needs a name.").textStyle(.caption).foregroundStyle(palette.text.color).padding(.top, 8)
            }
            StonePicker(selected: $model.stone).padding(.top, Metrics.large)
            NumberRow(title: "Daily aim", values: ProjectFormViewModel.aims, value: $model.dailyAim) { $0 == 0 ? "None" : Wording.duration($0) } spoken: {
                $0 == 0 ? "None" : Wording.spokenDuration($0)
            }
            if !isNew {
                Button("Archive project") {
                    Task { if await model.archive() { dismiss() } }
                }
                .buttonStyle(TextButtonStyle())
                .accessibilityHint("Its sessions stay in the garden")
                .padding(.leading, -Metrics.medium)
            }
        }
    }
}

/// Six stones in a tray. The chosen one is wet, and has been raked round.
private struct StonePicker: View {
    @Binding var selected: Pebble

    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let radius: CGFloat = 17
    /// Two rows of three, so that every stone is easy to hit.
    private static let columns = 3
    private static let row: CGFloat = 84

    private func centre(_ index: Int, width: CGFloat) -> CGPoint {
        let column = index % Self.columns, row = index / Self.columns
        // Set down by hand, and not on a grid.
        let shift = [CGSize(width: 4, height: 3), CGSize(width: -8, height: -4), CGSize(width: 6, height: 5),
                     CGSize(width: -5, height: -2), CGSize(width: 9, height: 3), CGSize(width: -4, height: -5)][index % 6]
        return CGPoint(x: width * (CGFloat(column) + 0.5) / CGFloat(Self.columns) + shift.width, y: Self.row * (CGFloat(row) + 0.5) + 6 + shift.height)
    }

    var body: some View {
        SandTray(height: Self.row * 2 + 12) { width in
            Pebble.allCases.enumerated().map { index, pebble in
                SandScene.Plot(centre: centre(index, width: width), outline: pebble.outline(radius: Self.radius),
                               rings: pebble == selected ? 4 : 0, spacing: 4.6)
            }
        } content: { width in
            ForEach(Array(Pebble.allCases.enumerated()), id: \.element) { index, pebble in
                Button {
                    haptics?.press()
                    selected = pebble
                } label: {
                    StoneView(pebble: pebble, mood: pebble == selected ? .working : .settled, radius: Self.radius)
                        .frame(width: width / 3.4, height: Self.row - 6)
                        .contentShape(.rect)
                }
                .buttonStyle(StonePressStyle())
                .accessibilityLabel(pebble.name)
                .accessibilityAddTraits(pebble == selected ? .isSelected : [])
                .position(centre(index, width: width))
            }
        }
    }
}

#if DEBUG
#Preview("Project, dark") { PreviewStage(.loaded, arguments: ["-screen", "project"]) { RootView(app: $0) } }
#Preview("Project, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-screen", "project"]) { RootView(app: $0) } }
#Preview("Project, loading, dark") { PreviewStage(.loading, arguments: ["-screen", "project"]) { RootView(app: $0) } }
#Preview("Project, loading, light") { PreviewStage(.loading, scheme: .light, arguments: ["-screen", "project"]) { RootView(app: $0) } }
#Preview("Project, empty, dark") { PreviewStage(.empty, arguments: ["-screen", "project"]) { RootView(app: $0) } }
#Preview("Project, empty, light") { PreviewStage(.empty, scheme: .light, arguments: ["-screen", "project"]) { RootView(app: $0) } }
#Preview("Project, error, dark") { PreviewStage(.error, arguments: ["-screen", "project"]) { RootView(app: $0) } }
#Preview("Project, error, light") { PreviewStage(.error, scheme: .light, arguments: ["-screen", "project"]) { RootView(app: $0) } }
#Preview("New project, dark") { PreviewStage(.loaded, arguments: ["-screen", "new"]) { RootView(app: $0) } }
#Preview("New project, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-screen", "new"]) { RootView(app: $0) } }
#Preview("New project, loading, dark") { PreviewStage(.loading, arguments: ["-screen", "new"]) { RootView(app: $0) } }
#Preview("New project, loading, light") { PreviewStage(.loading, scheme: .light, arguments: ["-screen", "new"]) { RootView(app: $0) } }
#Preview("New project, error, dark") { PreviewStage(.error, arguments: ["-screen", "new"]) { RootView(app: $0) } }
#Preview("New project, error, light") { PreviewStage(.error, scheme: .light, arguments: ["-screen", "new"]) { RootView(app: $0) } }
#endif
