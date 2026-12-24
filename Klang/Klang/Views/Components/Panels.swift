import SwiftUI

/// The empty state: the Mass in a room of its own, a sentence about what goes here, and the thing that fills it.
/// Where there is little height, as in a half sheet, the Mass gives way before the words do.
struct EmptyPanel: View {
    let title: String
    let message: String
    let state: MassState
    var actionTitle: String?
    var action: () -> Void = {}
    /// Another way on, said more quietly.
    var otherTitle: String?
    var otherAction: () -> Void = {}
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            // Scrolls only when the words alone are too tall, as at the largest text sizes.
            ViewThatFits(in: .vertical) {
                column(mass: 236)
                column(mass: 150)
                ScrollView { column(mass: 110) }
                    // The words dissolve above the buttons instead of running on behind them.
                    .mask {
                        VStack(spacing: 0) {
                            Color.black
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28)
                        }
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 6) {
                if let actionTitle { PrimaryButton(title: actionTitle, action: action) }
                if let otherTitle { TextButton(title: otherTitle, isQuiet: true, action: otherAction) }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, actionTitle == nil ? 0 : 16)
        }
    }

    private func column(mass: CGFloat) -> some View {
        VStack(spacing: 0) {
            MassView(state: state, diameter: mass).padding(.bottom, mass * 0.3)
            Text(title).type(.title).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Text(message).type(.body).foregroundStyle(palette.inkSoft.color).multilineTextAlignment(.center)
                .frame(maxWidth: 310).padding(.top, 10)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
    }
}

/// The error state: what happened, that the data is safe, and a retry that works. In a sheet it can also be closed.
struct FailurePanel: View {
    let failure: LoadFailure
    let retry: () async -> Void
    /// Offered only when the log is damaged and trying again can't help.
    var startOver: (() -> Void)?
    @State private var isRetrying = false
    @Environment(\.closeSheet) private var closeSheet

    var body: some View {
        EmptyPanel(title: "Couldn’t open the log", message: failure.message, state: .cracked,
                   actionTitle: isRetrying ? "Trying" : "Try again", action: tryAgain,
                   otherTitle: failure == .damaged && startOver != nil ? "Start a new log" : nil, otherAction: startOver ?? {})
        .overlay(alignment: .topTrailing) {
            if closeSheet.sheet != nil { IconButton(icon: .close, label: "Close", action: closeSheet.action).padding(.trailing, 12) }
        }
    }

    private func tryAgain() {
        guard !isRetrying else { return }
        isRetrying = true
        Task {
            await retry()
            isRetrying = false
        }
    }
}

/// In a sheet: asks once before a damaged log is left behind. The safe answer is the bright one.
struct StartOverPanel: View {
    /// Returns false if it failed, which keeps the sheet open.
    let confirm: () async -> Bool
    @State private var hasFailed = false
    @State private var isWorking = false
    @Environment(\.closeSheet) private var closeSheet

    var body: some View {
        EmptyPanel(title: "Start a new log?",
                   message: hasFailed ? "That didn’t work. The old file is where it was, and nothing has been changed."
                       : "Klang will open with nothing in it. The old file is kept on this phone, but its sessions won’t be shown.",
                   state: .cold, actionTitle: "Not now", action: closeSheet.action, otherTitle: "Start a new log", otherAction: startOver)
            .overlay(alignment: .topTrailing) {
                IconButton(icon: .close, label: "Close", action: closeSheet.action).padding(.trailing, 12)
            }
    }

    private func startOver() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            hasFailed = await !confirm()
            isWorking = false
            if !hasFailed { closeSheet() }
        }
    }
}

/// One line of bad news that does not stop the work.
struct NoticeLine: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(Heat.color(0.6)).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(text).type(.label).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }
}

/// The only divider there is.
struct Hairline: View {
    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale

    var body: some View {
        palette.rule.color.frame(height: 1 / max(scale, 1)).accessibilityHidden(true)
    }
}

/// A placeholder bar. Loading screens are built from these at the size of the real thing.
struct Bone: View {
    var width: CGFloat?
    var height: CGFloat
    @Environment(\.palette) private var palette

    var body: some View {
        RoundedRectangle(cornerRadius: min(height / 2, 7), style: .continuous)
            .fill(palette.ink.color.opacity(palette.isBright ? 0.07 : 0.08))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

/// A cold ring with the light in the room going slowly round it.
struct IdleRing: View {
    var hasDial = true
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        ZStack {
            if motion.isReduced {
                RingSteel(studio: palette.studio, hasDial: hasDial)
            } else {
                TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                    let angle = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.2) / 3.2 * 2 * .pi
                    RingSteel(studio: Studio(lightX: cos(angle) * 0.94, lightY: sin(angle) * 0.94, isBright: palette.isBright),
                              hasDial: hasDial)
                }
            }
            RingScale()
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

private struct Loading: ViewModifier {
    @Environment(\.motion) private var motion

    func body(content: Content) -> some View {
        // The real screens scroll; a loading screen taller than the phone is cut off at the bottom instead.
        let page = content.frame(minHeight: 0, maxHeight: .infinity, alignment: .top).clipped()
        Group {
            if motion.isReduced {
                page
            } else {
                TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                    page.opacity(0.78 + 0.22 * cos(timeline.date.timeIntervalSinceReferenceDate * 2.4))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

extension View {
    func loading() -> some View { modifier(Loading()) }
}

#Preview("Empty") { EmptyPanel(title: "Nothing planned yet", message: "Build a session.", state: .cold, actionTitle: "Build").background { Ground() } }
#Preview("Failure") { FailurePanel(failure: .damaged, retry: {}, startOver: {}).background { Ground() } }
#Preview("Start over") { StartOverPanel { true }.background { Ground() } }
