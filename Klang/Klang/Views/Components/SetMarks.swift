import SwiftUI

/// A short mark for each set. Done ones glow, hotter towards the last, and the one you are on stands tall.
struct SetMarks: View {
    let done: Int
    let target: Int
    var isCurrent = true
    var height: CGFloat = 14
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: height * 0.36) {
            ForEach(0..<max(target, isCurrent ? done + 1 : done), id: \.self) { index in
                let isNext = isCurrent && index == done
                Capsule()
                    .fill(index < done ? heat(index) : palette.ink.color.opacity(isNext ? 1 : 0.28))
                    .frame(width: max(height * 0.15, 2), height: isNext ? height : height * 0.6)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private func heat(_ index: Int) -> Color {
        let share = Double(index + 1) / Double(max(target, 1))
        return Heat.color(palette.isBright ? 0.42 + 0.2 * share : 0.46 + 0.4 * share)
    }
}
