import SwiftUI

/// A ring on a gimbal, the size of a check box. Undone it stands at an angle; done, it swings round to face
/// you and closes on a tick. The same thing the instrument does, once for every line of a list.
struct RingMark: View {
    var isDone: Bool

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let side = 26 * min(scale, 1.5)
        Swinging(share: isDone ? 1 : 0, palette: palette)
            .frame(width: 26, height: 26)
            .scaleEffect(side / 26)
            .frame(width: side, height: side)
            .animation(environment.motion(.spring(response: 0.38, dampingFraction: 0.66)), value: isDone)
            .accessibilityHidden(true)
    }

    /// The width of the ring and its angle both come from one number, so it is drawn again for every step.
    private struct Swinging: View, @preconcurrency Animatable {
        var share: Double
        var palette: Palette

        var animatableData: Double {
            get { share }
            set { share = newValue }
        }

        var body: some View {
            Canvas { context, size in
                let middle = CGPoint(x: size.width / 2, y: size.height / 2), radius = size.width / 2 - 1.2, on = min(max(share, 0), 1)
                var ring = context
                ring.translateBy(x: middle.x, y: middle.y)
                ring.rotate(by: .degrees(-38 * (1 - share)))
                let width = radius * (0.4 + 0.6 * share), oval = CGRect(x: -width, y: -radius, width: width * 2, height: radius * 2)
                let tone = palette.textQuiet.mixed(with: palette.text, by: on)
                // The far edge first, shifted, so that the ring has a thickness to turn.
                ring.stroke(Path(ellipseIn: oval.offsetBy(dx: 1.6 * (1 - on), dy: 0)), with: .color(tone.opacity(0.55).color), lineWidth: 1)
                ring.fill(Path(ellipseIn: oval), with: .color(palette.text.opacity(on).color))
                ring.stroke(Path(ellipseIn: oval), with: .color(tone.color), lineWidth: 1.6)
                var tick = Path()
                tick.move(to: CGPoint(x: middle.x - 5, y: middle.y + 0.4))
                tick.addLine(to: CGPoint(x: middle.x - 1.5, y: middle.y + 3.9))
                tick.addLine(to: CGPoint(x: middle.x + 5.2, y: middle.y - 3.6))
                context.stroke(tick.trimmedPath(from: 0, to: max(on * 1.6 - 0.6, 0)), with: .color(palette.ground.color),
                               style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

/// A line that is done or not. All of it can be tapped.
struct CheckRow: View {
    var title: String
    var isDone: Bool
    var action: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics

    var body: some View {
        Button {
            haptics?.click()
            action()
        } label: {
            HStack(spacing: 14) {
                RingMark(isDone: isDone)
                Text(title).textStyle(.body).foregroundStyle(palette.text.color).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 50)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(isDone ? [.isSelected] : [])
    }
}

#Preview {
    @Previewable @State var isDone = false
    CheckRow(title: "Rail pass voucher", isDone: isDone) { isDone.toggle() }
        .padding()
        .background(Palette.dark.ground.color)
}
