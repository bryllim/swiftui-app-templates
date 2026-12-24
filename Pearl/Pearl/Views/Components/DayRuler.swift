import SwiftUI

/// Picks a day of any month by sliding a pearl along 31 marks.
struct DayRuler: View {
    @Binding var day: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let count = 31

    var body: some View {
        GeometryReader { proxy in
            let step = proxy.size.width / CGFloat(Self.count)
            ZStack {
                ForEach(1...Self.count, id: \.self) { mark in
                    let distance = abs(mark - day)
                    // Marks part around the pearl.
                    Capsule()
                        .fill(Palette.ink.faded(mark % 7 == 1 ? 0.5 : 0.24))
                        .frame(width: 1.5, height: mark % 7 == 1 ? 14 : 8)
                        .opacity(distance == 0 ? 0 : distance == 1 ? 0.5 : 1)
                        .position(x: (CGFloat(mark) - 0.5) * step, y: proxy.size.height / 2)
                }
                PearlMark(.bright, size: 26).position(x: (CGFloat(day) - 0.5) * step, y: proxy.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { move(to: $0.location.x, step: step) })
            .onSidewaysDrag { move(to: $0.location.x, step: step) }
        }
        .frame(height: Space.target)
        .sensoryFeedback(Haptic.tick, trigger: day)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Due day")
        .accessibilityValue("Day \(day) of each month")
        .accessibilityAdjustableAction { direction in
            day = min(max(day + (direction == .increment ? 1 : -1), 1), Self.count)
        }
    }

    private func move(to x: CGFloat, step: CGFloat) {
        let mark = min(max(Int(x / step) + 1, 1), Self.count)
        guard mark != day else { return }
        withAnimation(Motion.touch.animation(reduced: reduceMotion)) { day = mark }
    }
}

#Preview("Ruler") {
    @Previewable @State var day = 12
    DayRuler(day: $day).padding(Space.edge).background(Palette.sheet)
}
