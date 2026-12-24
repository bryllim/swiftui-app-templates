import SwiftUI

/// The stone, a sentence and a way forward. Shared by every empty, failed and finished screen.
struct StateMessage: View {
    var stone: StoneLook
    var title: String
    var message: String?
    var actionTitle: String?
    var action: () -> Void = {}
    /// A second way forward, as words alone.
    var otherTitle: String?
    var other: () -> Void = {}

    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: Metrics.wide)
                    StoneView(look: stone, diameter: min(262, proxy.size.width * 0.68))
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: Metrics.wide)
                    Headline(title)
                    if let message {
                        Text(message).textStyle(.body).foregroundStyle(palette.textQuiet.color)
                            .padding(.top, 12)
                    }
                    if let actionTitle {
                        Button(actionTitle, action: action).buttonStyle(PrimaryButtonStyle())
                            .padding(.top, 28)
                    }
                    if let otherTitle {
                        Button(otherTitle, action: other).buttonStyle(TextButtonStyle()).frame(maxWidth: .infinity).padding(.top, 6)
                    }
                }
                .fixedSize(horizontal: false, vertical: proxy.size.height < 100)
                .padding(.horizontal, Metrics.margin)
                .padding(.bottom, Metrics.large)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .fadesUnderCrown()
        }
    }
}

/// A screen that could not be filled. Trying again is offered when it could help, and starting over only when nothing else can.
struct FailureMessage: View {
    var failure: LoadFailure
    var retry: () async -> Void

    @Environment(Router.self) private var router

    var body: some View {
        StateMessage(stone: .mascot(.split), title: failure.title, message: failure.message, actionTitle: failure.canRetry ? "Try again" : nil,
                     action: { Task { await retry() } }, otherTitle: failure.canStartOver ? "Start with no decks" : nil) { router.sheet = .startOver }
    }
}
