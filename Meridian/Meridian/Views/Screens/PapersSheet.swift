import SwiftUI

/// The documents to have in hand before leaving.
struct PapersSheet: View {
    @State private var model: PapersViewModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette

    init(model: PapersViewModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onClose = onClose
    }

    var body: some View {
        BottomSheet(title: "Papers", onDismissed: onClose) {
            SheetStage(model: model, height: 300) { bones } page: { page($0) }
        }
        .task { await model.observe() }
    }

    private func page(_ content: PapersContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if content.papers.isEmpty {
                SheetMessage(mood: .idle, title: "No papers listed", message: "Passport, visa, insurance. Add what \(content.trip) needs and check each off once it is in hand.")
            } else {
                Text("\(content.ready.done) of \(content.ready.total) ready for \(content.trip)").textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.bottom, Metrics.small)
            }
            ForEach(content.papers) { paper in
                HStack(spacing: 0) {
                    CheckRow(title: paper.title, isDone: paper.isReady) { Task { await model.toggle(paper.id) } }
                    IconButton(icon: .close, label: "Remove \(paper.title)", size: 15) { Task { await model.remove(paper) } }.padding(.trailing, -14).opacity(0.7)
                }
                .hairline(leading: 40)
            }
            HStack(spacing: 0) {
                FieldRow(title: "Add", text: $model.newTitle, prompt: "Another paper").onSubmit { add() }
                if !model.newTitle.trimmed.isEmpty { Button("Add", action: add).textStyle(.bodyStrong).foregroundStyle(palette.text.color).buttonStyle(PressStyle()).frame(minWidth: 52, minHeight: 50) }
            }
            .padding(.top, Metrics.small)
        }
    }

    private func add() { Task { await model.add() } }

    private var bones: some View {
        VStack(alignment: .leading, spacing: 0) {
            SkeletonBar("3 of 4 ready for Japan", .body).padding(.bottom, Metrics.small)
            ForEach(["Passport", "Entry form", "Travel insurance", "Rail pass voucher"], id: \.self) { SkeletonBar($0, .body).frame(minHeight: 50).padding(.leading, 40) }
        }
    }
}

#if DEBUG
#Preview("Papers, dark") { PreviewStage(.now, sheets: [.papers]) }
#Preview("Papers, light") { PreviewStage(.now, sheets: [.papers], scheme: .light) }
#Preview("Papers, loading, dark") { PreviewStage(.now, .loading, sheets: [.papers]) }
#Preview("Papers, loading, light") { PreviewStage(.now, .loading, sheets: [.papers], scheme: .light) }
#Preview("Papers, error, dark") { PreviewStage(.now, .error, sheets: [.papers]) }
#Preview("Papers, error, light") { PreviewStage(.now, .error, sheets: [.papers], scheme: .light) }
#endif
