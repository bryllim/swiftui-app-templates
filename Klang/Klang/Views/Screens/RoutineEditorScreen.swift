import SwiftUI

/// Build or change a session. Two pages in one sheet: the lifts in it, and the list to add from.
struct RoutineEditorScreen: View {
    @State var viewModel: RoutineEditorViewModel
    var changed: () -> Void = {}
    @State private var isPicking = false
    @State private var isAskingToDiscard = false
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion
    @Environment(\.closeSheet) private var closeSheet
    @Environment(\.sheetRefusals) private var refusals

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                EditorSkeleton()
            case .failed(let failure):
                FailurePanel(failure: failure) { await viewModel.load() }
            case .empty, .loaded:
                ZStack {
                    if isPicking {
                        ExercisePicker(viewModel: viewModel, done: { withAnimation(motion.move) { isPicking = false } })
                            .transition(motion.isReduced ? .opacity : .move(edge: .trailing))
                    } else {
                        editor.transition(motion.isReduced ? .opacity : .move(edge: .leading))
                    }
                }
            }
        }
        .foregroundStyle(palette.ink.color)
        .sheetLocked(viewModel.hasChanges)
        .onChange(of: refusals) { withAnimation(motion.move) { isAskingToDiscard = true } }
        .task { await viewModel.load() }
    }

    private var editor: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SheetHeader(title: viewModel.isNew ? "New session" : "Edit session", close: tryToClose)
                    @Bindable var model = viewModel
                    KlangField(prompt: "Name", text: $model.name, style: .body).padding(.top, 10)
                    Text(viewModel.summary ?? "No lifts yet").type(.label).foregroundStyle(palette.inkSoft.color)
                        .contentTransition(motion.isReduced ? .opacity : .numericText())
                        .animation(motion.swap, value: viewModel.summary)
                        .padding(.top, 12).padding(.bottom, 22)
                    if viewModel.items.isEmpty {
                        VStack(spacing: 40) {
                            MassView(state: .cold, diameter: 170, isLive: false)
                            Text("Add the lifts you do. They are done in the order you add them.").type(.body)
                                .foregroundStyle(palette.inkSoft.color).multilineTextAlignment(.center).frame(maxWidth: 290)
                        }
                        .frame(maxWidth: .infinity).padding(.top, 34).padding(.bottom, 34)
                    } else {
                        RoutineItemList(viewModel: viewModel)
                    }
                    TextButton(title: "Add a lift", icon: .plus) {
                        withAnimation(motion.move) { isPicking = true }
                    }
                    .frame(maxWidth: .infinity, alignment: viewModel.items.isEmpty ? .center : .leading)
                    .padding(.top, 8)
                    if !viewModel.isNew {
                        VStack(alignment: .leading, spacing: 0) {
                            ConfirmButton(title: "Delete session", question: "Press again to delete it") {
                                Task { if await viewModel.delete() { finish() } }
                            }
                            Text("What you have already logged stays in the log.").type(.label).foregroundStyle(palette.inkSoft.color)
                        }
                        .padding(.top, 34)
                    }
                }
                .sheetPage()
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            if let notice = viewModel.notice { NoticeLine(text: notice).padding(.horizontal, 24) }
            if isAskingToDiscard { discardBar } else { saveBar }
        }
    }

    private var saveBar: some View {
        PrimaryButton(title: viewModel.missing ?? "Save") {
            Task { if await viewModel.save() { finish() } }
        }
        .disabled(!viewModel.canSave)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private var discardBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You have unsaved changes.").type(.strong)
            HStack(spacing: 28) {
                TextButton(title: "Discard changes", action: closeSheet.action)
                TextButton(title: "Keep editing", isQuiet: true) { withAnimation(motion.move) { isAskingToDiscard = false } }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
    }

    private func tryToClose() {
        if viewModel.hasChanges { withAnimation(motion.move) { isAskingToDiscard = true } } else { closeSheet() }
    }

    private func finish() {
        changed()
        closeSheet()
    }
}

private struct EditorSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Bone(width: 180, height: 24).padding(.top, 10)
            Bone(width: 130, height: 16).padding(.top, 38)
            Bone(height: 1).padding(.top, 20)
            Bone(width: 200, height: 14).padding(.top, 16).padding(.bottom, 14)
            ForEach([110.0, 170, 90, 180], id: \.self) { width in
                Bone(width: width, height: 18).padding(.top, 28)
                Bone(width: 200, height: 12).padding(.top, 12)
            }
        }
        .sheetPage()
        .frame(maxHeight: .infinity, alignment: .top)
        .loading()
    }
}

#Preview("Populated") {
    let data = SeedData.make(now: Date(), calendar: .current)
    let device = QuietDevice()
    let context = AppContext(repository: MockWorkoutRepository(data: data), screen: device, alerts: device)
    return RoutineEditorScreen(viewModel: RoutineEditorViewModel(routineID: data.routines.first?.id, context: context))
}
#Preview("Loading") { RoutineEditorScreen(viewModel: RoutineEditorViewModel(routineID: nil, context: .demo(.loading))) }
#Preview("Empty") { RoutineEditorScreen(viewModel: RoutineEditorViewModel(routineID: nil, context: .demo(.empty))) }
#Preview("Error") { RoutineEditorScreen(viewModel: RoutineEditorViewModel(routineID: nil, context: .demo(.error))) }
