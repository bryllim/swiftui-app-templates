import SwiftUI

/// How to be asked, for this deck.
struct StudyModesSheet: View {
    let model: StudyViewModel
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "How to answer", onDismissed: onDismissed) {
            ModeList(model: model)
        } footer: {
            EmptyView()
        }
    }
}

private struct ModeList: View {
    let model: StudyViewModel

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.dismissSheet) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            ForEach(model.modes) { mode in
                let words = Wording.mode(mode), isChosen = mode == model.mode
                RowButton {
                    haptics?.tick()
                    Task { await model.ask(mode) }
                    dismiss()
                } label: {
                    HStack(alignment: typeSize.isAccessibilitySize ? .top : .center, spacing: Metrics.medium) {
                        IconView(mode.icon)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(words.name).textStyle(isChosen ? .bodyStrong : .body)
                            Text(words.detail).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        CutRectangle(corner: 1).fill(palette.text.color).frame(width: 18, height: 2).opacity(isChosen ? 1 : 0)
                    }
                    .foregroundStyle(palette.text.color)
                    .multilineTextAlignment(.leading)
                    .padding(.vertical, 14)
                    .contentShape(.rect)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
                .overlay(alignment: .top) { if mode != model.modes.first { Rectangle().fill(palette.hairline.color).frame(height: 1) } }
            }
        }
    }
}

#if DEBUG
#Preview("Modes") { PreviewStage(.loaded) { ModesPreview(model: $0.study($0.sampleRoute)) } }
#Preview("Modes, light") { PreviewStage(.loaded, scheme: .light) { ModesPreview(model: $0.study($0.sampleRoute)) } }

private struct ModesPreview: View {
    @State var model: StudyViewModel

    var body: some View { StudyModesSheet(model: model) {}.task { await model.load() } }
}
#endif
