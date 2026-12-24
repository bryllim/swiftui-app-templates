import SwiftUI

/// Rows that are dim until they pass the reading line, one lit at a time as the page scrolls.
///
/// The line starts on the first row, so something is lit before anyone scrolls, and climbs to the middle of the
/// screen as the rows come up to meet it. All of it is worked out from geometry while drawing: scrolling never
/// touches state, so it never lays anything out again.
private struct ReadingLine: ViewModifier {
    /// Middle of the first row, in the page.
    let start: CGFloat
    @Environment(\.palette) private var palette
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityVoiceOverEnabled) private var isSpoken

    func body(content: Content) -> some View {
        // As dim as each ground allows while the words still pass 4.5 to 1.
        let dim = contrast == .increased || isSpoken ? 0.8 : palette.isBright ? 0.6 : 0.5
        content
            .visualEffect { [start] view, geometry in
                view.opacity(dim + (1 - dim) * Self.light(geometry, start: start))
            }
            .overlay(alignment: .leading) {
                Capsule().fill(.primary).frame(width: 14, height: 1.5).offset(x: -24)
                    .visualEffect { [start] view, geometry in view.opacity(Self.light(geometry, start: start)) }
                    .accessibilityHidden(true)
            }
    }

    nonisolated private static func light(_ geometry: GeometryProxy, start: CGFloat) -> Double {
        guard let window = geometry.bounds(of: .scrollView(axis: .vertical)) else { return 1 }
        let onScreen = geometry.frame(in: .scrollView(axis: .vertical)).midY
        let scrolled = max(geometry.frame(in: .named(ReadingPage.name)).midY - onScreen, 0)
        let line = max(start - scrolled * 0.55, min(start, window.height * 0.42))
        let near = max(0, 1 - abs(onScreen - line) / 46)
        return near * near * (3 - 2 * near)
    }
}

enum ReadingPage {
    /// The coordinate space of everything that scrolls. Put it on the content, not on the scroll view.
    static let name = "reading page"
}

extension View {
    /// Lit while it is on the reading line. `start` is where the first row of the list is, from `readingStart`.
    func readingLine(start: CGFloat) -> some View { modifier(ReadingLine(start: start)) }

    /// Reports the middle of this row. It changes with the layout and not with scrolling, because it is measured
    /// against the page. Give nil to every row but the first.
    func readingStart(_ start: Binding<CGFloat>?) -> some View {
        background {
            if let start {
                GeometryReader { proxy in
                    let middle = proxy.frame(in: .named(ReadingPage.name)).midY
                    Color.clear.onAppear { start.wrappedValue = middle }.onChange(of: middle) { _, new in start.wrappedValue = new }
                }
            }
        }
    }
}

/// One lift in the plan: what, how many, how heavy.
struct LiftRow: View {
    let lift: PlannedLift
    let unit: WeightUnit
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isTall = typeSize.isAccessibilitySize
        let layout = isTall ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 14))
        layout {
            Text(lift.exercise.name).type(.row).lineLimit(isTall ? 3 : 1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: isTall ? 28 : 0) {
                Text("\(lift.sets) × \(lift.reps)").type(.label).frame(minWidth: isTall ? nil : 58, alignment: .trailing)
                Text(lift.weight.isZero ? "body" : WeightFormat.number(lift.weight, in: unit)).type(.label)
                    .frame(minWidth: 58, alignment: .trailing)
            }
            .fixedSize()
        }
        .padding(.vertical, isTall ? 10 : 0)
        .frame(minHeight: 50)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lift.exercise.name)
        .accessibilityValue("\(lift.sets) sets of \(lift.reps)" + (lift.weight.isZero ? "" : " at \(WeightFormat.text(lift.weight, in: unit))"))
    }
}
