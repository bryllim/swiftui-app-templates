import SwiftUI

/// The order habits appear in. Drag a row by its grip.
struct ArrangeSheet: View {
    @State var model: ArrangeViewModel
    /// The names it will probably show, so the sheet opens at the height it will keep.
    var expected: [String] = []
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Reorder", onDismissed: onDismissed) {
            LoadingStage(isLoading: model.state.isLoading) {
                ArrangeSkeleton(names: expected.isEmpty ? SkeletonBar.samples : expected)
            } content: {
                switch model.state {
                case .loading:
                    EmptyView()
                case .empty:
                    DismissingMessage(title: "Nothing to reorder", message: "Add a habit or two first.")
                case .failed(let failure):
                    StateMessage(failure: failure, isCompact: true, retry: model.retry)
                case .loaded(let rows):
                    ReorderList(rows: rows, onMove: model.move, onDrop: { Task { await model.commit() } },
                                onNudge: { id, offset in Task { await model.nudge(id, by: offset) } })
                }
            }
        }
        .notice(model.notice, onDismiss: model.dismissNotice)
        .task { await model.load() }
    }
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { ArrangeSheet(model: $0.arrange(), onDismissed: {}) } }
#Preview("Loading") { PreviewStage(.loading) { ArrangeSheet(model: $0.arrange(), onDismissed: {}) } }
#Preview("Empty") { PreviewStage(.empty) { ArrangeSheet(model: $0.arrange(), onDismissed: {}) } }
#Preview("Failed") { PreviewStage(.error) { ArrangeSheet(model: $0.arrange(), onDismissed: {}) } }
#endif
