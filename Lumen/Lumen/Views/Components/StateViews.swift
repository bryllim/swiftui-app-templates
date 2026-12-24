import SwiftUI

/// The light, a sentence and a way forward. Shared by every empty and failed screen.
struct StateMessage: View {
    var state: LumenState
    var title: String
    var message: String?
    var actionTitle: String?
    /// Another way on, said more quietly.
    var otherTitle: String?
    var isCompact = false
    var action: () -> Void = {}
    var otherAction: () -> Void = {}

    @Environment(\.palette) private var palette

    var body: some View {
        if isCompact {
            column(diameter: 104)
        } else {
            // Scrolls only when the words are too tall, as at the largest text sizes.
            ViewThatFits(in: .vertical) {
                column(diameter: 190)
                ScrollView { column(diameter: 120) }
                    .scrollIndicators(.hidden)
                    .mask { EdgeFade() }
            }
        }
    }

    private func column(diameter: CGFloat) -> some View {
        VStack(spacing: 0) {
            if !isCompact { Spacer(minLength: Metrics.large) }
            LumenView(state: state, diameter: diameter)
                .padding(isCompact ? Metrics.wide : 60)
                // In a sheet the light has to fade out before the sheet's edge would cut it.
                .mask {
                    if isCompact {
                        RadialGradient(colors: [.black, .clear], center: .center, startRadius: 58, endRadius: 52 + Metrics.wide)
                    } else {
                        Rectangle().padding(-200)
                    }
                }
            VStack(spacing: 10) {
                Text(title).textStyle(.title).foregroundStyle(palette.text.color)
                    .accessibilityAddTraits(.isHeader)
                if let message {
                    Text(message).textStyle(.body).foregroundStyle(palette.textQuiet.color)
                        .frame(maxWidth: 300)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            if !isCompact { Spacer(minLength: Metrics.large) }
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, Metrics.large)
                    .padding(.bottom, isCompact || otherTitle != nil ? 0 : Metrics.medium)
            }
            if let otherTitle {
                Button(otherTitle, action: otherAction)
                    .buttonStyle(TextButtonStyle())
                    .padding(.top, Metrics.hair)
                    .padding(.bottom, isCompact ? 0 : Metrics.small)
            }
        }
        .padding(.horizontal, isCompact ? 0 : Metrics.margin)
        .frame(maxWidth: .infinity, maxHeight: isCompact ? nil : .infinity)
    }
}

extension StateMessage {
    /// - Parameter startOver: Offered only when the journal is damaged and trying again can't help.
    init(failure: LoadFailure, isCompact: Bool = false, retry: @escaping () async -> Void, startOver: (() -> Void)? = nil) {
        self.init(state: .eclipsed, title: failure.title, message: failure.message, actionTitle: "Try again",
                  otherTitle: failure.canStartOver && startOver != nil ? "Start a new journal" : nil, isCompact: isCompact,
                  action: { Task { await retry() } }, otherAction: startOver ?? {})
    }
}

/// A state message inside a sheet whose way forward is to close the sheet.
struct DismissingMessage: View {
    var state = LumenState.asleep
    var title: String
    var message: String
    var actionTitle = "Close"

    @Environment(\.dismissSheet) private var dismissSheet

    var body: some View {
        StateMessage(state: state, title: title, message: message, actionTitle: actionTitle, isCompact: true, action: dismissSheet)
    }
}

/// A change that did not go through, said without taking the screen away. Leaves by itself.
struct NoticeBanner: View {
    var notice: Notice
    var onDismiss: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: onDismiss) {
            HStack(spacing: 14) {
                LumenView(state: .eclipsed, diameter: 22).allowsHitTesting(false)
                Text(notice.text).textStyle(.caption).foregroundStyle(palette.text.color)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(palette.raised.color, in: .rect(cornerRadius: 24))
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(LinearGradient(colors: [palette.rim.opacity(palette.isDark ? 0.18 : 0.9).color, .clear],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityHint("Dismisses this message")
        .task(id: notice.id) {
            AccessibilityNotification.Announcement(notice.text).post()
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { onDismiss() }
        }
    }
}

extension View {
    /// Shows a notice above the bottom edge of a screen or sheet.
    func notice(_ notice: Notice?, onDismiss: @escaping () -> Void) -> some View {
        modifier(NoticeHost(notice: notice, onDismiss: onDismiss))
    }
}

private struct NoticeHost: ViewModifier {
    var notice: Notice?
    var onDismiss: () -> Void

    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let notice {
                    NoticeBanner(notice: notice, onDismiss: onDismiss)
                        .padding(.horizontal, Metrics.medium)
                        .padding(.bottom, Metrics.small)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(environment.motion(Motion.settle), value: notice)
            .onChange(of: notice) { _, new in
                if new != nil { haptics?.refused() }
            }
    }
}

#Preview("States") {
    VStack {
        StateMessage(failure: LoadFailure(RepositoryError.unreadable), isCompact: true, retry: {}, startOver: {})
        NoticeBanner(notice: Notice("That didn't save. Try it once more.")) {}
    }
    .padding()
    .background(Palette.dark.ground.color)
}
