import SwiftUI

/// Every lift there is, dim until it reaches the reading line. Search it, or type a name that is not there and add it.
struct ExercisePicker: View {
    let viewModel: RoutineEditorViewModel
    let done: () -> Void
    @State private var equipment: Equipment = .barbell
    @State private var firstRow: CGFloat = 40
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var model = viewModel
        VStack(spacing: 0) {
            SheetHeader(title: "Add a lift", closeLabel: "Back to the session", close: done).padding(.horizontal, 24).padding(.top, 2)
            KlangField(prompt: "Search or name a new one", text: $model.query, style: .body, icon: .search).padding(.horizontal, 24).padding(.top, 10)
            if let notice = viewModel.notice { NoticeLine(text: notice).padding(.horizontal, 24) }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let name = viewModel.newExerciseName { creator(name) }
                    ForEach(Array(viewModel.matches.enumerated()), id: \.element.id) { index, exercise in
                        row(exercise).readingLine(start: firstRow).readingStart(index == 0 ? $firstRow : nil)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                // The last lift can still be brought up to the line.
                .padding(.bottom, 180)
                .coordinateSpace(name: ReadingPage.name)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(palette.raised.color)
    }

    private func row(_ exercise: Exercise) -> some View {
        let isPlanned = viewModel.isPlanned(exercise)
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 14))
        return Button {
            viewModel.add(exercise)
            viewModel.query = ""
            done()
        } label: {
            layout {
                Text(exercise.name).type(.row).multilineTextAlignment(.leading)
                if !isLarge { Spacer(minLength: 0) }
                Text(isPlanned ? "In the session" : exercise.equipment.name).type(.label)
            }
            .padding(.vertical, isLarge ? 10 : 0)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(isPlanned ? "Adds it a second time" : "Adds it to the session")
    }

    private func creator(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Not in the list yet. What is \(name) done with?").type(.strong).fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], spacing: 6) {
                ForEach(Equipment.allCases, id: \.self) { kind in
                    let isSelected = kind == equipment
                    Button { equipment = kind } label: {
                        Text(kind.name).type(.labelStrong).lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle((isSelected ? palette.ink : palette.inkSoft).color)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .overlay(alignment: .bottom) { if isSelected { Rectangle().fill(palette.ink.color).frame(height: 1.5) } }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(QuietStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            PrimaryButton(title: "Add \(name)") {
                Task { if await viewModel.createExercise(equipment: equipment) { done() } }
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 26)
    }
}

#Preview("Exercise picker") {
    ExercisePicker(viewModel: RoutineEditorViewModel(routineID: nil, context: .demo()), done: {})
}
