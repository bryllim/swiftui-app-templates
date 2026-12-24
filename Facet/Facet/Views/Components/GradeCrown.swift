import SwiftUI

/// The four answers, each a face of the crown with the wait it leads to under it.
struct GradeCrown: View {
    var waits: [Grade: String]
    /// The answer put forward after something was typed or chosen. It is lit, and the others are still there.
    var suggestion: Grade?
    /// The answer a drag is heading for, and how nearly it is there.
    var aim: Grade?
    var strength: CGFloat
    var choose: (Grade) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var pressed: Grade?

    var body: some View {
        if typeSize.isAccessibilitySize { list } else { crown }
    }

    private var crown: some View {
        GeometryReader { proxy in
            let shape = CrownGeometry(size: proxy.size, count: Grade.allCases.count), lit = pressed ?? aim ?? suggestion
            ZStack(alignment: .topLeading) {
                CrownFaces(count: shape.count, light: CGFloat((lit ?? .good).rawValue - 1), strength: pressed != nil ? 1 : aim != nil ? strength : suggestion == nil ? 0 : 0.8)
                ForEach(Grade.allCases) { grade in
                    Button { choose(grade) } label: {
                        label(grade)
                            .frame(width: proxy.size.width / CGFloat(shape.count) - 4, height: proxy.size.height)
                            .contentShape(.rect)
                    }
                    .buttonStyle(FaceStyle { isDown in
                        if isDown { pressed = grade } else if pressed == grade { pressed = nil }
                    })
                    .accessibilityAddTraits(grade == suggestion ? .isSelected : [])
                    .position(x: shape.middle(grade.rawValue - 1), y: (proxy.size.height - CrownGeometry.girdle) / 2)
                }
            }
        }
        .frame(height: 78)
        .animation(Motion.tap, value: pressed)
    }

    private func label(_ grade: Grade) -> some View {
        VStack(spacing: 3) {
            Text(Wording.grade(grade)).textStyle(.bodyStrong).foregroundStyle(palette.text.color)
            Text(waits[grade] ?? "").textStyle(.small).foregroundStyle(palette.textQuiet.color)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(Wording.grade(grade)), again in \(waits[grade] ?? "")")
    }

    /// At the largest sizes four words no longer fit side by side.
    private var list: some View {
        VStack(spacing: 0) {
            ForEach(Grade.allCases) { grade in
                Button { choose(grade) } label: {
                    HStack {
                        Text(Wording.grade(grade)).textStyle(.bodyStrong).foregroundStyle(palette.text.color).underline(grade == suggestion)
                        Spacer(minLength: Metrics.small)
                        Text(waits[grade] ?? "").textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                    }
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .frame(minHeight: Metrics.target)
                    .contentShape(.rect)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("\(Wording.grade(grade)), again in \(waits[grade] ?? "")")
                .accessibilityAddTraits(grade == suggestion ? .isSelected : [])
                .overlay(alignment: .top) { Rectangle().fill(palette.hairline.color).frame(height: 1) }
            }
        }
    }
}

/// Reports being held, so that the crown can light the face under the finger.
private struct FaceStyle: ButtonStyle {
    var onPress: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onChange(of: configuration.isPressed) { _, isDown in onPress(isDown) }
    }
}
