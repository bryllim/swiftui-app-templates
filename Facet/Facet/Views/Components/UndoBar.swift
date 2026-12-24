import SwiftUI

/// Says that something was deleted, for a few seconds, and offers it back.
struct UndoBar: View {
    let model: UndoViewModel
    /// Whether the crown is under it. What it covers then dissolves only as far as the crown, which has to stay in sight.
    var isAboveCrown = false

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment

    var body: some View {
        ZStack {
            if let offer = model.offer {
                HStack(spacing: Metrics.medium) {
                    Text(offer.title).textStyle(.caption).lineLimit(2)
                    Spacer(minLength: 0)
                    Button {
                        haptics?.tick()
                        Task { await model.undo() }
                    } label: {
                        Text("Undo").textStyle(.bodyStrong).frame(minWidth: 52, minHeight: Metrics.target).contentShape(.rect)
                    }
                    .buttonStyle(PressStyle())
                }
                .foregroundStyle(palette.onFill.color)
                .padding(.leading, 18)
                .padding(.trailing, 12)
                .padding(.vertical, 5)
                .frame(minHeight: 54)
                .background { CutRectangle(corner: 11).fill(palette.fill.color) }
                .padding(.horizontal, Metrics.margin)
                // What it covers dissolves first, or lines of the page would stick out above and below it.
                .background {
                    LinearGradient(stops: [.init(color: palette.ground.opacity(0).color, location: 0), .init(color: palette.ground.color, location: 0.3)],
                                   startPoint: .top, endPoint: .bottom)
                        .padding(.top, -34).padding(.bottom, isAboveCrown ? 0 : -90).allowsHitTesting(false)
                }
                .id(offer.id)
                .transition(.focus)
                .accessibilityElement(children: .contain)
            }
        }
        .animation(environment.motion(Motion.focus), value: model.offer)
        .onChange(of: model.offer) { _, offer in
            // It is not where VoiceOver is looking, and will not be there for long.
            if let offer { AccessibilityNotification.Announcement("\(offer.title). Undo is available.").post() }
        }
    }
}
