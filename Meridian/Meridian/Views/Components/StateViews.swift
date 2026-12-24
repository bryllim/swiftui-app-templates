import SwiftUI

/// The instrument, a sentence and a way forward. Shared by every empty and failed screen.
struct StateMessage: View {
    var mood: Mood
    var title: String
    var message: String
    var actionTitle: String?
    var action: () -> Void = {}
    /// A second, quieter way on.
    var asideTitle: String?
    var aside: () -> Void = {}

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            // It fills the screen when it can and scrolls when the words are too large for that.
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: Metrics.large)
                    GyroView(state: GyroState(mood: mood), diameter: min(276, proxy.size.height * (typeSize.isAccessibilitySize ? 0.26 : 0.42)), hasEntrance: true, label: mood.spoken)
                    Spacer(minLength: Metrics.large).frame(maxHeight: 64)
                    VStack(spacing: 10) {
                        Text(title).textStyle(.title).foregroundStyle(palette.text.color).accessibilityAddTraits(.isHeader)
                        Text(message).textStyle(.body).foregroundStyle(palette.textQuiet.color).frame(maxWidth: 300)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: Metrics.large)
                    if let actionTitle {
                        Button(actionTitle, action: action).buttonStyle(PrimaryButtonStyle()).padding(.bottom, asideTitle == nil ? 48 : 0)
                    }
                    if let asideTitle { QuietButton(title: asideTitle, action: aside).padding(.bottom, Metrics.medium) }
                }
                .padding(.horizontal, Metrics.margin)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

extension StateMessage {
    init(failure: LoadFailure, root: RootViewModel, retry: @escaping () async -> Void) {
        self.init(mood: .lost, title: failure.title, message: failure.message, actionTitle: "Try again", action: { Task { await retry() } },
                  asideTitle: failure.canStartOver ? "Start with no trips" : nil, aside: { root.show(.startOver) })
    }
}
