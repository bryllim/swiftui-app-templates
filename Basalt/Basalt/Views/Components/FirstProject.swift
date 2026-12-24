import SwiftUI

/// The empty garden. It asks one question, and the answer is typed where the question was.
struct FirstProject: View {
    var layout: StageLayout
    var onAdd: (String) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @State private var name = ""
    @State private var isNaming = false
    @FocusState private var isFocused: Bool

    var body: some View {
        if isNaming {
            // The keyboard's own Done adds it. A button of ours would be underneath.
            TextField("Name", text: $name, prompt: Text("Name").foregroundStyle(palette.textQuiet.color))
                .textFieldStyle(.plain)
                .textStyle(.display)
                .multilineTextAlignment(.center)
                .foregroundStyle(palette.text.color)
                .tint(palette.text.color)
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit { onAdd(name) }
                .padding(.horizontal, Metrics.margin)
                .position(x: layout.size.width / 2, y: layout.centre.y + layout.stone * 2.3)
                .onAppear { isFocused = true }
                .transition(.blurFade)
        } else {
            UnderStone(layout: layout) {
                StateWords(title: "What will you work on?", message: "Every minute you give it leaves a ring.", actionTitle: "Add a project") {
                    withAnimation(environment.motion(Motion.settle)) { isNaming = true }
                }
            }
            .transition(.blurFade)
        }
    }
}

/// The sand under the stone, for a few words in the middle of it. They scroll when the text is too large to fit.
struct UnderStone<Content: View>: View {
    var layout: StageLayout
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content.frame(maxHeight: .infinity)
            ScrollView { content.padding(.vertical, Metrics.medium) }.fadingEdges(top: 16, bottom: 16)
        }
        .padding(.top, layout.centre.y + layout.stone * 1.5)
        .padding(.bottom, layout.safeBottom + 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
