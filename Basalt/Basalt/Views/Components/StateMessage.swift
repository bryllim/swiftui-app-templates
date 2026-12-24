import SwiftUI

/// The stone, a sentence and a way forward. Shared by every empty and failed place.
struct StateMessage: View {
    var stone = Pebble.egg
    var mood = StoneMood.settled
    var title: String
    var message: String
    var actionTitle: String
    /// A quieter second way on, for when the first can't help.
    var otherTitle: String?
    var otherAction: () -> Void = {}
    var action: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 40) {
                    StoneView(pebble: stone, mood: mood, radius: 62, hasShadow: true)
                    StateWords(title: title, message: message, actionTitle: actionTitle, otherTitle: otherTitle, otherAction: otherAction, action: action)
                }
                .padding(.vertical, Metrics.large)
                // A little above the middle, where the stone at home is.
                .padding(.bottom, proxy.size.height * 0.06)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// The same without a stone, for home, which has one already.
struct StateWords: View {
    var title: String
    var message: String
    var actionTitle: String
    /// A quieter second way on, for when the first can't help.
    var otherTitle: String?
    var otherAction: () -> Void = {}
    var action: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: Metrics.large) {
            VStack(spacing: 10) {
                Text(title).textStyle(.display).foregroundStyle(palette.text.color)
                    .accessibilityAddTraits(.isHeader)
                Text(message).textStyle(.body).foregroundStyle(palette.textQuiet.color).frame(maxWidth: 300)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .layOnSand(palette)
            VStack(spacing: Metrics.small) {
                Button(actionTitle, action: action).buttonStyle(PrimaryButtonStyle())
                if let otherTitle {
                    Button(otherTitle, action: otherAction).buttonStyle(TextButtonStyle()).layOnSand(palette)
                }
            }
        }
        .padding(.horizontal, Metrics.margin)
        .frame(maxWidth: .infinity)
    }
}

extension StateMessage {
    /// - Parameter startOver: Offered only when the garden is damaged and trying again can't help.
    init(failure: LoadFailure, retry: @escaping () async -> Void, startOver: @escaping () -> Void) {
        self.init(mood: .cracked, title: failure.title, message: failure.message, actionTitle: "Try again",
                  otherTitle: failure.canStartOver ? "Start a new garden" : nil, otherAction: startOver) { Task { await retry() } }
    }
}

extension StateWords {
    init(failure: LoadFailure, retry: @escaping () async -> Void, startOver: @escaping () -> Void) {
        self.init(title: failure.title, message: failure.message, actionTitle: "Try again",
                  otherTitle: failure.canStartOver ? "Start a new garden" : nil, otherAction: startOver) { Task { await retry() } }
    }
}
