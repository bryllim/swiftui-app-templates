import SwiftUI

/// An order's route: one hairline, a mark at each stop, and the steel ball as far along it as the order is.
/// Drag along it to look at another moment.
struct RouteLine: View, Animatable {
    var progress: Double
    let name: String
    var ball = 28.0
    /// Empty line before the first stop and after the last.
    var margin = 0.0
    /// Words that keep under the ball as it goes.
    var note: String?
    var look: ((Double) -> Void)?
    var letGo: () -> Void = {}
    @Environment(\.isStandIn) private var isStandIn

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { proxy in
                let start = margin + ball / 2, reach = proxy.size.width - start * 2
                ZStack(alignment: .bottomLeading) {
                    Rectangle().fill(isStandIn ? Tone.pale : .rule).frame(height: 1)
                    Rectangle().fill(isStandIn ? Tone.pale : .type).frame(width: start + reach * progress, height: 1)
                    ForEach(OrderJourney.Stage.allCases, id: \.self) { stage in
                        Rectangle().fill(isStandIn ? Tone.pale : stage.position <= progress ? .type : .rule)
                            .frame(width: 1, height: 7)
                            .offset(x: start + reach * stage.position, y: 7)
                    }
                    // The lamps stay where they are while the ball goes by, in steps so the same few pictures serve.
                    ObjectView(.steelBall(isDull: false), light: ((0.5 - progress) * 12).rounded() / 10)
                        .frame(width: ball, height: ball)
                        .offset(x: margin + reach * progress)
                        .allowsHitTesting(false)
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 8)
                .contentShape(.rect)
                .modifier(Scrubbing(start: start, reach: reach, look: look, letGo: letGo))
            }
            .frame(height: max(ball + 24, 60))
            if let note {
                Following(place: progress, start: margin + ball / 2, margin: margin) {
                    Text(note).type(.figure).foregroundStyle(.typeSoft)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(note ?? progress.formatted(.percent.precision(.fractionLength(0))))
    }
}

/// Centres its one child under a place on the route, and stops it at the margins. Words too long for the line wrap.
private struct Following: Layout {
    let place: Double
    let start: Double
    let margin: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        return CGSize(width: width, height: subviews.first?.sizeThatFits(room(width)).height ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let words = subviews.first else { return }
        let width = words.sizeThatFits(room(bounds.width)).width, centre = start + (bounds.width - start * 2) * place
        let x = min(max(centre - width / 2, margin), max(bounds.width - margin - width, margin))
        words.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY), proposal: room(bounds.width))
    }

    private func room(_ width: Double) -> ProposedViewSize { ProposedViewSize(width: max(width - margin * 2, 0), height: nil) }
}

private struct Scrubbing: ViewModifier {
    let start: Double
    let reach: Double
    let look: ((Double) -> Void)?
    let letGo: () -> Void

    func body(content: Content) -> some View {
        if let look {
            content.onSidewaysDrag { look((Double($0.location.x) - start) / max(reach, 1)) } ended: { _ in letGo() }
        } else {
            content
        }
    }
}

#Preview("Route") {
    VStack(spacing: 60) {
        RouteLine(progress: 0.5, name: "On its way")
        RouteLine(progress: 0.78, name: "On its way", ball: 72, note: "Tue 9 Dec, 15:00")
    }
    .padding(20)
    .background(.ground)
}
