import SwiftUI

/// What one face of a wheel says. The part after the decimal point is set small, so whole numbers stay huge.
struct WheelFigure: Equatable, Sendable {
    var whole: String
    var fraction: String?

    init(_ text: String) {
        let parts = text.split(whereSeparator: { $0 == "." || $0 == "," })
        whole = parts.first.map(String.init) ?? text
        fraction = parts.count > 1 ? (text.contains(",") ? "," : ".") + parts[1] : nil
    }
}

/// A numeral the width of the screen that is also its own control: spin it. It keeps going when flicked, slows
/// down, and always stops on a weight that can be loaded.
struct NumberWheel: View {
    let label: String
    let spokenValue: String
    let unit: String
    /// Point size of the whole number.
    let size: CGFloat
    /// Distance between one face and the next.
    let pitch: CGFloat
    /// Light from hot steel above, from 0 to 1.
    var glow = 0.0
    /// The figure so many steps away from the current one. Nil past either end.
    let figure: (Int) -> WheelFigure?
    let nudge: (Int) -> Void

    /// How far the wheel stands from its current face, in faces.
    @State private var offset = 0.0
    @State private var spent = 0
    @State private var coasting: Task<Void, Never>?
    @State private var clicks = 0
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        WheelFaces(offset: offset, figure: figure, column: column, size: size, pitch: pitch, glow: glow)
            .overlay { unitMark }
            .animation(motion.settle, value: column)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(spin)
            .sensoryFeedback(.selection, trigger: clicks)
            .onDisappear { coasting?.cancel() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(spokenValue)
            .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
    }

    /// Room for as many digits as the wheel shows now. Every whole number ends at its right edge, so 125 stands
    /// still when it turns into 127.5.
    private var column: CGFloat { CGFloat(figure(0)?.whole.count ?? 1) * size * 0.8 }

    /// Level with the top of the numeral, over the place where decimals go. It belongs to the wheel's housing and
    /// not to a face, so it never turns.
    private var unitMark: some View {
        let height = max(size * 0.15, 15)
        return Text(unit).font(TypeStyle.font(size: height, weight: .semibold)).foregroundStyle(palette.inkSoft.color)
            .fixedSize().frame(width: 0, alignment: .leading)
            .offset(x: column / 2 + size * (0.05 - WheelFaces.overhang), y: (height - size) * 0.35)
    }

    private var spin: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                coasting?.cancel()
                turn(to: -value.translation.height / pitch)
            }
            .onEnded { value in
                let left = -(value.predictedEndTranslation.height - value.translation.height) / pitch
                spent = 0
                coast(by: min(max(left, -14), 14))
            }
    }

    /// `total` is measured from where the finger went down.
    private func turn(to total: Double) {
        let steps = Int(total.rounded())
        if steps != spent {
            step(steps - spent)
            spent = steps
        }
        offset = resisted(total - Double(steps))
    }

    private func step(_ steps: Int) {
        guard figure(steps.signum()) != nil else { return }
        nudge(steps)
        clicks += 1
    }

    /// Past the last face there is nothing to turn to, so the wheel only gives a little.
    private func resisted(_ share: Double) -> Double {
        figure(share > 0 ? 1 : -1) == nil ? share * 0.25 : share
    }

    /// Runs down like something with weight, then drops onto the nearest face.
    private func coast(by distance: Double) {
        coasting = Task { @MainActor in
            if !motion.isReduced, abs(distance) > 0.6 {
                let began = offset, landing = (began + distance).rounded(), length = 0.34 + min(abs(distance) * 0.07, 0.75)
                let start = ContinuousClock.now
                var passed = 0
                while !Task.isCancelled {
                    let share = min((ContinuousClock.now - start) / .seconds(length), 1)
                    let place = began + (landing - began) * (1 - pow(1 - share, 3))
                    let steps = Int(place.rounded())
                    if steps != passed {
                        step(steps - passed)
                        passed = steps
                    }
                    offset = resisted(place - Double(steps))
                    if share >= 1 { break }
                    try? await Task.sleep(for: .milliseconds(8))
                }
            }
            guard !Task.isCancelled else { return }
            withAnimation(motion.settle) { offset = 0 }
        }
    }
}

/// The faces, laid round a drum. They all follow from one number, so it has to animate as one.
private struct WheelFaces: View, Animatable {
    var offset: Double
    let figure: (Int) -> WheelFigure?
    let column: CGFloat
    let size: CGFloat
    let pitch: CGFloat
    let glow: Double
    @Environment(\.palette) private var palette

    nonisolated var animatableData: Double {
        get { offset }
        set { offset = newValue }
    }

    /// Radians between faces.
    private let spacing = 0.86
    /// How far the numerals stand left of the middle, as a share of their size, to balance what hangs on the right.
    static let overhang = 0.1

    var body: some View {
        ZStack {
            ForEach(-2...2, id: \.self) { index in
                if let figure = figure(index) {
                    let angle = (Double(index) - offset) * spacing
                    if abs(angle) < 1.45 {
                        face(figure, nearness: max(0, 1 - abs(Double(index) - offset)))
                            .scaleEffect(x: 0.86 + 0.14 * cos(angle), y: cos(angle))
                            .offset(y: sin(angle) / spacing * pitch)
                            .opacity(pow(max(cos(angle), 0), 1.2))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The drum turns away into the dark at the top and bottom.
        .mask {
            LinearGradient(stops: [
                .init(color: .clear, location: 0.05), .init(color: .black, location: 0.31),
                .init(color: .black, location: 0.69), .init(color: .clear, location: 0.95)
            ], startPoint: .top, endPoint: .bottom)
        }
    }

    private func face(_ figure: WheelFigure, nearness: Double) -> some View {
        let near = nearness * nearness * (3 - 2 * nearness)
        // The decimals hang off the right of the whole number, so whole numbers stay in one column.
        return Text(figure.whole).font(TypeStyle.font(size: size, isTabular: false)).tracking(-size * 0.03)
            .foregroundStyle(ink(near))
            .overlay(alignment: .trailingFirstTextBaseline) {
                Text(figure.fraction ?? "").font(TypeStyle.font(size: size * 0.36, isTabular: false))
                    .foregroundStyle(ink(near)).fixedSize()
                    .alignmentGuide(.trailing) { $0[.leading] }
            }
            .fixedSize()
            .frame(width: column, height: pitch, alignment: .trailing)
            .offset(x: -size * Self.overhang)
    }

    /// Lit from above by the room, and by the ring when it is hot.
    private func ink(_ near: Double) -> LinearGradient {
        let strength = 0.8 + 0.2 * near
        let heat = Heat.channels((palette.isBright ? 0.42 : 0.66) + 0.2 * glow), top = palette.ink.channels
        let share = glow * near * (palette.isBright ? 0.6 : 0.75)
        let lit = Color(.sRGB, red: top.red + (heat.red - top.red) * share, green: top.green + (heat.green - top.green) * share,
                        blue: top.blue + (heat.blue - top.blue) * share)
        return LinearGradient(stops: [
            .init(color: lit.opacity(strength), location: 0.14), .init(color: palette.ink.color.opacity(strength), location: 0.52),
            .init(color: palette.ink.color.opacity(strength * (palette.isBright ? 0.86 : 0.72)), location: 0.86)
        ], startPoint: .top, endPoint: .bottom)
    }
}

#Preview("Number wheel") {
    @Previewable @State var steps = 43
    NumberWheel(label: "Weight", spokenValue: "", unit: "kg", size: 124, pitch: 122, glow: 0.6,
                figure: { WheelFigure((20 + Double(steps + $0) * 2.5).formatted()) }, nudge: { steps += $0 })
        .frame(height: 250).frame(maxHeight: .infinity).background { Ground() }
}
