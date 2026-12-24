import SwiftUI

/// What a screen says when it has no pages to show: the glass, one line, one explanation, one way on, and now and then a quieter one.
struct StateMessage: View {
    let poise: GlassDrop.Poise
    var sky: MoodBlend?
    let title: String
    let message: String
    /// The room the glass gets. Less on a short screen, so the button stays clear of what's below it.
    var glass: CGFloat = 312
    var actionTitle: String?
    var action: () -> Void = {}
    var otherTitle: String?
    var otherAction: () -> Void = {}

    @Shades private var shades
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            GlassDrop(poise: poise, size: typeSize.isAccessibilitySize ? 190 : glass, place: MapPoint(x: 0.5, y: 0.36), sky: sky, isTouchable: true)
                .padding(.bottom, typeSize.isAccessibilitySize ? 0 : -Space.small)
            Text(title)
                .typeset(.headline)
                .foregroundStyle(shades.strong)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .typeset(.body)
                .foregroundStyle(shades.soft)
                .padding(.top, Space.snug)
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(SolidButtonStyle())
                    .padding(.top, Space.roomy + Space.hair)
            }
            if let otherTitle {
                Button(otherTitle, action: otherAction)
                    .buttonStyle(TextButtonStyle())
                    .padding(.top, Space.small)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 330)
        .padding(.horizontal, Space.margin)
        .frame(maxWidth: .infinity)
    }
}

extension StateMessage {
    /// The whole journal won't open. A new one is offered only when the file is damaged and trying again can't help.
    init(failure: JournalFailure, retry: @escaping () async -> Void, startOver: @escaping () -> Void) {
        self.init(
            poise: .dimmed, title: "Your journal won’t open", message: failure.explanation, actionTitle: "Try again",
            action: { Task { await retry() } },
            otherTitle: failure == .unreadable ? "Start a new journal" : nil, otherAction: startOver
        )
    }
}

/// A message with the writing bar under it, as large as there is room for.
struct MessageOverBar: View {
    let message: StateMessage
    /// For a screen that draws under the clock and the home indicator.
    var insets = EdgeInsets()

    var body: some View {
        var compact = message
        compact.glass = 210
        return ViewThatFits(in: .vertical) {
            message.padding(.bottom, WritingBar.height + Space.wide)
            compact.padding(.bottom, WritingBar.height + Space.wide)
            ScrollView { compact.padding(.top, Space.wide).padding(.bottom, WritingBar.height + Space.wide) }
        }
        .frame(maxHeight: .infinity)
        .padding(.top, insets.top)
        .padding(.bottom, insets.bottom)
    }
}

extension JournalFailure {
    var explanation: String {
        switch self {
        case .unreadable: "The file is damaged. Nothing in it has been changed, and it stays on this phone if you start a new journal."
        case .unavailable, .stillReadable: "The file is there but couldn’t be read. Nothing has been changed."
        case .fromNewerVersion: "It was saved by a newer version of Vellum. Update the app to open it. Nothing has been changed."
        case .unwritable: "This page couldn’t be saved. Your phone may be out of space. The words are still here."
        case .missing: "This page isn’t in the journal any more."
        }
    }
}

#Preview("Failed") {
    StateMessage(failure: .unreadable, retry: {}, startOver: {})
        .background { AuraView(blend: MoodBlend(.clear), presence: 0.4) }
}
