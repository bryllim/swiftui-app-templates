import SwiftUI

extension View {
    /// Keeps a screen up to date for as long as it is open: with every change to the library, and with the calendar.
    /// Reviews fall due overnight, when nothing in the library has changed but the answer to "what is due" has.
    func observing(_ model: some ScreenModel) -> some View { modifier(Observing(model: model)) }
}

private struct Observing<Model: ScreenModel>: ViewModifier {
    let model: Model

    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .task { await model.observe() }
            .onChange(of: phase) { _, phase in
                if phase == .active { Task { await model.load() } }
            }
    }
}
