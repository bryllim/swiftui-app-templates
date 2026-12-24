import SwiftUI

/// What a sheet shows when it has nothing to show: a small stone, a sentence and a way on.
struct SheetMessage: View {
    var stone: StoneLook
    var title: String
    var message: String
    var actionTitle: String
    var action: () -> Void
    /// A second way on, as words alone.
    var otherTitle: String?
    var other: () -> Void = {}

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StoneView(look: stone, diameter: 150).frame(maxWidth: .infinity).padding(.vertical, 26)
            Text(title).textStyle(.heading).foregroundStyle(palette.text.color).accessibilityAddTraits(.isHeader)
            Text(message).textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, 4)
            Button(actionTitle, action: action).buttonStyle(PrimaryButtonStyle()).padding(.top, 24)
            if let otherTitle { Button(otherTitle, action: other).buttonStyle(TextButtonStyle()).frame(maxWidth: .infinity).padding(.top, 6) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The four states of a sheet that reads something before it can be used.
struct SheetStates<Value, Bones: View, Content: View>: View {
    var state: LoadState<Value>
    /// Said when what the sheet was opened for is no longer there.
    var gone: LoadFailure
    var retry: () async -> Void
    @ViewBuilder var skeleton: Bones
    @ViewBuilder var content: (Value) -> Content

    @Environment(Router.self) private var router
    @Environment(\.dismissSheet) private var dismiss
    @Environment(\.self) private var environment

    var body: some View {
        ZStack(alignment: .top) {
            switch state {
            case .loading: Skeleton(label: "Loading") { skeleton }.transition(.focus)
            case .empty:
                SheetMessage(stone: .mascot(.waiting), title: gone.title, message: gone.message, actionTitle: "Close", action: dismiss).transition(.focus)
            case .loaded(let value): content(value).transition(.focus)
            case .failed(let failure):
                SheetMessage(stone: .mascot(.split), title: failure.title, message: failure.message, actionTitle: failure.canRetry ? "Try again" : "Close", action: {
                    if failure.canRetry { Task { await retry() } } else { dismiss() }
                }, otherTitle: failure.canStartOver ? "Start with no decks" : nil) { router.sheet = .startOver }
                .transition(.focus)
            }
        }
        .animation(environment.motion(Motion.focus), value: state.kind)
    }
}
