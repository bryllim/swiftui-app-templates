import SwiftUI

/// Seven days as points of light. A brighter point is a fuller day.
struct WeekLights: View {
    var week: [WeekPoint]
    var today: Day
    var warmth: Double
    /// Leaves out the initials and draws in to the size of a line of text, for rows.
    var isCompact = false

    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            ForEach(week) { point in
                VStack(spacing: 10) {
                    light(point)
                        .frame(width: isCompact ? 11 : 38, height: isCompact ? 11 : 18)
                    if !isCompact {
                        Text(Wording.initial(point.day.weekday))
                            .textStyle(.small)
                            .foregroundStyle(point.day == today ? palette.text.color : palette.textQuiet.color)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func light(_ point: WeekPoint) -> some View {
        let size: CGFloat = isCompact ? 5 : 9
        let temperature = palette.temperature(warmth)
        ZStack {
            if point.day == today, !isCompact {
                Circle().strokeBorder(palette.outline.color, lineWidth: 1).frame(width: size + 9, height: size + 9)
            }
            if point.level > 0 {
                // Partly done days are dimmer, but never so dim that they look missed.
                let level = 0.4 + 0.6 * point.level
                Halo(color: palette.isDark ? temperature.glow : temperature.limb, diameter: size, reach: 1.1,
                     strength: (palette.isDark ? 0.7 : 0.9) * point.level)
                Circle().fill(lit(temperature).opacity(level).color).frame(width: size, height: size)
            } else {
                Circle().fill(palette.outline.opacity(point.isAsked ? 0.62 : 0.4).color)
                    .frame(width: point.isAsked ? size * 0.62 : size * 0.3, height: point.isAsked ? size * 0.62 : size * 0.3)
            }
        }
    }

    /// Points this small cannot carry a gradient, so on a pale ground they take the deeper colour.
    private func lit(_ temperature: Temperature) -> Pigment {
        palette.isDark ? temperature.face : temperature.limb.mixed(with: temperature.glow, by: 0.5)
    }
}
