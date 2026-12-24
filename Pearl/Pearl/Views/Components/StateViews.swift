import SwiftUI

/// The pearl, a sentence and a way forward. Used for every empty and failed screen.
struct StateMessage: View {
    var mood = PearlMood.waiting
    /// Whole screens give the pearl more room than sheets and sections do.
    var fillsPage = false
    let title: String
    let message: String
    var actionTitle: String?
    var action: () -> Void = {}
    var secondaryTitle: String?
    var secondaryAction: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            LivingPearl(mood: mood)
                .frame(maxWidth: fillsPage ? 208 : 112)
                .padding(.bottom, fillsPage ? 72 : 40)
            Text(title)
                .typeStyle(.title)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 12)
            Text(message)
                .typeStyle(.body)
                .foregroundStyle(Palette.inkSoft)
                .frame(maxWidth: 310)
                .padding(.bottom, 32)
            if let actionTitle {
                Button(actionTitle, action: action).buttonStyle(.primaryAction)
            }
            if let secondaryTitle {
                Button(secondaryTitle, action: secondaryAction)
                    .buttonStyle(.plainAction)
                    .padding(.top, 8)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, Space.edge)
    }
}

/// The failed state every screen shares: what happened, whether anything is lost, and a retry.
struct FailureMessage: View {
    let failure: LoadFailure
    let retry: () async -> Void
    let startOver: () async -> Void

    var body: some View {
        switch failure {
        case .unavailable:
            StateMessage(
                mood: .lost, fillsPage: true,
                title: "Couldn't open your ledger",
                message: "It is still on this phone and nothing in it has changed.",
                actionTitle: "Try again",
                action: { Task { await retry() } }
            )
        case .unreadable:
            StateMessage(
                mood: .lost, fillsPage: true,
                title: "Your ledger can't be read",
                message: "Part of the file is damaged. Try again, or start a new one. The old file stays on this phone either way.",
                actionTitle: "Try again",
                action: { Task { await retry() } },
                secondaryTitle: "Start a new ledger",
                secondaryAction: { Task { await startOver() } }
            )
        }
    }
}

/// A grey stand-in for something still loading.
struct SkeletonBlock: View {
    var width: CGFloat?
    var height: CGFloat = 16
    var radius: CGFloat = 6

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Palette.skeleton)
            .frame(maxWidth: width ?? .infinity)
            .frame(height: height)
    }
}

/// Stands in for a `SectionHeading`.
struct SkeletonHeading: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).typeStyle(.heading).skeletonText()
            if let detail { Text(verbatim: detail).typeStyle(.body).skeletonText() }
        }
        .padding(.top, Space.section)
        .padding(.bottom, 10)
    }
}

/// Rows of the right shape for lists.
struct SkeletonRows: View {
    private static let samples = [
        ("Bread, eggs, butter", "Groceries", "$11.35"), ("Coffee, Pilot Lane", "Eating out", "$4.80"),
        ("Haircut", "Everything else", "$36.00"), ("Transit card top-up", "Getting around", "$24.00")
    ]
    var count = 4
    var hasIcons = true

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { row in
                let sample = Self.samples[row % Self.samples.count]
                HStack(alignment: .top, spacing: 16) {
                    if hasIcons { Circle().fill(Palette.skeleton).frame(width: 24, height: 24).padding(.top, 1) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: sample.0).typeStyle(.label).skeletonText()
                        Text(verbatim: sample.1).typeStyle(.caption).skeletonText()
                    }
                    Spacer()
                    Text(verbatim: sample.2).typeStyle(.amount).skeletonText()
                }
                .lineLimit(1)
                .padding(.vertical, 13)
            }
        }
    }
}

private struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    TimelineView(.animation) { timeline in
                        GeometryReader { proxy in
                            let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.7) / 1.7
                            LinearGradient(
                                colors: [.clear, Palette.ink.faded(0.22).color(scheme), .clear],
                                startPoint: .leading, endPoint: .trailing
                            )
                            .frame(width: proxy.size.width * 0.6)
                            .offset(x: proxy.size.width * (phase * 1.9 - 0.7))
                        }
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading")
    }
}

extension View {
    /// Turns sample text into bars. Being real text, it wraps and scales like what replaces it.
    func skeletonText() -> some View {
        // Redaction fades the color itself, so full ink comes out about as strong as `skeleton`.
        foregroundStyle(Palette.ink).redacted(reason: .placeholder)
    }

    /// Marks a skeleton layout as loading.
    func skeleton() -> some View { modifier(Shimmer()) }
}

#Preview("Failure") {
    FailureMessage(failure: .unreadable, retry: {}, startOver: {})
        .frame(maxHeight: .infinity)
        .background(Palette.ground)
}

#Preview("Skeleton") {
    SkeletonRows().skeleton().padding().background(Palette.ground)
}
