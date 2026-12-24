import SwiftUI

/// Shows a screen's skeleton while it loads, then the screen in the same place.
///
/// Most loads finish before anyone could see a skeleton, and one that came and went would only be a flicker. So
/// nothing shows for the first 0.3 seconds, and what shows then fades in.
struct Skeleton<Content: View>: View {
    /// Said once by VoiceOver, in place of everything inside.
    var label: String
    @ViewBuilder var content: Content

    @Environment(\.self) private var environment
    @State private var isShown = false

    static var patience: Duration { .milliseconds(300) }

    var body: some View {
        content
            .opacity(isShown ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityHidden(!isShown)
            .task {
                try? await Task.sleep(for: Self.patience)
                guard !Task.isCancelled else { return }
                withAnimation(environment.motion(Motion.focus)) { isShown = true }
            }
    }
}

/// Where words will be. It is laid out as text of the same kind and length, which is never drawn, so it takes the room
/// the words will take at every text size, on as many lines.
struct SkeletonText: View {
    var like: String
    var style: TextStyle

    @State private var line: CGFloat = 0

    init(_ like: String, _ style: TextStyle) { (self.like, self.style) = (like, style) }

    var body: some View {
        Text(like).textStyle(style).hidden()
            .background {
                Text("0").textStyle(style).fixedSize().hidden()
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { line = $0 }
            }
            .overlay {
                GeometryReader { proxy in
                    let lines = line > 0 ? max(Int((proxy.size.height / line).rounded()), 1) : 1, step = proxy.size.height / CGFloat(lines)
                    ForEach(0..<lines, id: \.self) { index in
                        // The last line of a paragraph stops short.
                        SkeletonBar(width: proxy.size.width * (lines > 1 && index == lines - 1 ? 0.55 : 1), height: max(line * 0.5, 4))
                            .frame(width: proxy.size.width, height: step, alignment: .leading)
                            .offset(y: step * CGFloat(index))
                    }
                }
            }
    }
}

/// One bar, with a slow light passing over all of them at once.
struct SkeletonBar: View {
    var width: CGFloat?
    var height: CGFloat

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reducesMotion)) { timeline in
            GeometryReader { proxy in
                // Measured across the window, so that separate bars are lit by one light.
                let box = proxy.frame(in: .global), place = reducesMotion ? -900 : Self.place(at: timeline.date)
                CutRectangle(corner: min(height / 4, 11)).fill(LinearGradient(
                    colors: [palette.hairline.color, palette.hairline.opacity(2.4).color, palette.hairline.color],
                    startPoint: UnitPoint(x: (place - 160 - box.minX) / max(box.width, 1), y: 0),
                    endPoint: UnitPoint(x: (place + 160 - box.minX) / max(box.width, 1), y: 0.2)))
            }
        }
        .frame(width: width, height: height)
        .frame(maxWidth: width == nil ? .infinity : nil)
    }

    private static func place(at date: Date) -> CGFloat {
        CGFloat(date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.4) / 3.4) * 1_100 - 260
    }
}

/// A `LineField` with nothing on it yet.
struct SkeletonField: View {
    var name: String
    var like: String
    var isWord = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            SkeletonText(name, .caption)
            SkeletonText(like, isWord ? .heading : .body).frame(minHeight: 34).padding(.bottom, 7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { SkeletonBar(width: nil, height: 1) }
    }
}
