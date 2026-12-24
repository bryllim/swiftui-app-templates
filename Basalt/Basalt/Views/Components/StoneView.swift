import Relief
import SwiftUI

/// The character: one basalt pebble. It has no face. It dries, gets wet, turns to the light, is lit all
/// round, and splits.
struct StoneView: View {
    var pebble = Pebble.egg
    var mood: StoneMood
    /// Half its mean width.
    var radius: CGFloat
    /// Where its shadow comes from when it is not lying in drawn sand.
    var hasShadow = false

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale
    @Environment(\.isOutlined) private var isOutlined

    private var scene: StoneScene {
        StoneScene(outline: pebble.outline(radius: radius), finish: mood.finish, scale: max(displayScale, 2),
                   isDark: palette.isDark, bearing: SandScenes.bearing)
    }

    var body: some View {
        Group {
            if isOutlined {
                // The hollow a stone would leave.
                Ring(outline: pebble.outline(radius: radius), centre: CGPoint(x: radius, y: radius), distance: 0).fill(MarkStyle(strength: 0.8))
            } else {
                Developed(picture: .stone(scene)).frame(width: radius * 2, height: radius * 2).background { if hasShadow { shadow } }
            }
        }
        .frame(width: radius * 2, height: radius * 2)
        .accessibilityHidden(true)
    }

    /// Two shadows: the dark line where it touches, and the long one away from the light.
    private var shadow: some View {
        let edge = Ring(outline: pebble.outline(radius: radius), centre: CGPoint(x: radius, y: radius), distance: -radius * 0.04)
        return ZStack {
            edge.fill(palette.shadow.color).blur(radius: radius * 0.16).offset(x: radius * 0.30, y: radius * 0.24)
            edge.fill(palette.shadow.color).blur(radius: radius * 0.05).offset(x: radius * 0.07, y: radius * 0.06)
        }
    }
}

/// The lit part of the stone's rim, which goes round with the rake.
struct StoneEdge: View {
    var pebble: Pebble
    var radius: CGFloat
    /// Where the light is, in degrees clockwise from the top.
    var angle: Double

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let scene = StoneScene(outline: pebble.outline(radius: radius), finish: StoneMood.working.finish,
                               scale: max(displayScale, 2), isDark: palette.isDark, part: .edge, bearing: SandScenes.bearing)
        Developed(picture: .stone(scene))
            .frame(width: scene.side, height: scene.side)
            .mask {
                AngularGradient(stops: [.init(color: .black, location: 0), .init(color: .clear, location: 0.11),
                                        .init(color: .clear, location: 0.80), .init(color: .black, location: 1)], center: .center)
                    .rotationEffect(.degrees(angle - 90))
            }
            .accessibilityHidden(true)
    }
}

#if DEBUG
/// Every mood at the two sizes it is seen at most.
struct CharacterSheet: View {
    var body: some View {
        Grid(horizontalSpacing: 24, verticalSpacing: 40) {
            ForEach([Array(StoneMood.allCases.prefix(3)), Array(StoneMood.allCases.suffix(3))], id: \.self) { row in
                GridRow {
                    ForEach(row) { mood in
                        VStack(spacing: 22) {
                            StoneView(mood: mood, radius: 104, hasShadow: true).frame(width: 260, height: 250)
                            StoneView(mood: mood, radius: 12, hasShadow: true).frame(width: 28, height: 28)
                            Text(mood.rawValue.capitalized).textStyle(.caption)
                        }
                    }
                }
            }
        }
        .padding(40)
    }
}

#Preview("The character, dark") {
    CharacterSheet().scaleEffect(0.4).foregroundStyle(Palette.dark.text.color).background(Palette.dark.ground.color)
        .basaltPalette().preferredColorScheme(.dark)
}
#endif
