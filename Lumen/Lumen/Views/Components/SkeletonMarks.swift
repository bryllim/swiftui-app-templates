import SwiftUI

/// What every flat mark is filled with: barely there in the dark, solid in the light.
struct MarkStyle: ShapeStyle {
    /// Hairlines and small dots are thinner than a bar, so they start a little stronger.
    var faint = 0.09
    /// Large areas catch less, or they would outshine everything round them.
    var bright = 0.9

    func resolve(in environment: EnvironmentValues) -> Color {
        environment.isCatchingLight ? .black.opacity(bright) : environment.palette.text.opacity(faint).color
    }
}

/// A quiet bar where words will be. It is laid out as text of the same kind and length,
/// which is never drawn, so it takes the room the words will take at every text size.
struct SkeletonBar: View {
    var like: String
    var style: TextStyle
    var alignment = Alignment.leading

    /// Names for lists nothing is known about yet. Only their lengths are used, and different
    /// ones keep the bars from lining up like a table.
    static let samples = ["Stretch", "Drink water", "Morning run", "Read ten pages", "Write it down", "Call home"]

    /// The height of one line, so that words that wrap get a bar for each line.
    @State private var line: CGFloat = 0

    init(_ like: String, _ style: TextStyle, alignment: Alignment = .leading) {
        (self.like, self.style, self.alignment) = (like, style, alignment)
    }

    var body: some View {
        Text(like).textStyle(style).hidden()
            .background {
                Text("0").textStyle(style).fixedSize().hidden()
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { line = $0 }
            }
            .overlay {
                GeometryReader { proxy in
                    let lines = line > 0 ? max(Int((proxy.size.height / line).rounded()), 1) : 1
                    let step = proxy.size.height / CGFloat(lines)
                    ForEach(0..<lines, id: \.self) { index in
                        // The last line of a paragraph stops short.
                        let width = proxy.size.width * (lines > 1 && index == lines - 1 ? 0.55 : 1)
                        Capsule().fill(MarkStyle(bright: 0.7))
                            .frame(width: width, height: line * 0.4)
                            .frame(width: proxy.size.width, height: step, alignment: alignment)
                            .offset(y: step * CGFloat(index))
                    }
                }
            }
    }
}

struct SkeletonLine: View {
    var body: some View {
        Rectangle().fill(MarkStyle(faint: 0.1)).frame(height: 1)
    }
}

struct SkeletonDot: View {
    var diameter: CGFloat

    var body: some View {
        Circle().fill(MarkStyle(faint: 0.26)).frame(width: diameter, height: diameter)
    }
}

/// The unlit disc itself. Where the light passes, its rim and the top of its face catch it.
struct SkeletonDisc: View {
    var diameter: CGFloat

    @Environment(\.isCatchingLight) private var isCatchingLight

    var body: some View {
        if isCatchingLight {
            ZStack {
                // A disc is solid, so a line that runs behind it must not show through.
                Circle().blendMode(.destinationOut)
                ZStack {
                    Circle().fill(RadialGradient(colors: [.black.opacity(0.26), .black.opacity(0.03)],
                                                 center: UnitPoint(x: 0.5, y: 0.05), startRadius: 0, endRadius: diameter * 0.95))
                    Circle().strokeBorder(.black.opacity(0.4), lineWidth: diameter * 0.05).blur(radius: diameter * 0.03)
                    Circle().strokeBorder(.black, lineWidth: max(diameter * 0.006, 1))
                }
                .clipShape(.circle)
            }
            .frame(width: diameter, height: diameter)
        } else {
            SettledDisc(diameter: diameter, warmth: 0.5, level: 0)
        }
    }
}

struct SkeletonIcon: View {
    var icon: Icon

    var body: some View {
        IconView(icon, size: 22).foregroundStyle(MarkStyle(faint: 0.2))
            .frame(minWidth: Metrics.target, minHeight: Metrics.target)
    }
}

/// A `LightTrack` before it is known where its light goes.
struct SkeletonTrack: View {
    var count: Int
    var index: Int

    var body: some View {
        GeometryReader { proxy in
            let run = proxy.size.width - LightTrack.thumb
            let middle = proxy.size.height / 2
            Capsule().fill(MarkStyle(faint: 0.14)).frame(width: run, height: 1.5).position(x: proxy.size.width / 2, y: middle)
            ForEach(0..<count, id: \.self) { stop in
                SkeletonDot(diameter: 5)
                    .position(x: LightTrack.thumb / 2 + run * CGFloat(stop) / CGFloat(max(count - 1, 1)), y: middle)
            }
            SkeletonDisc(diameter: LightTrack.thumb)
                .position(x: LightTrack.thumb / 2 + run * CGFloat(index) / CGFloat(max(count - 1, 1)), y: middle)
        }
        .frame(height: LightTrack.height)
    }
}

/// A `WordChoice`, in a `ChoiceGroup` when it has a title.
struct SkeletonChoices: View {
    var title: String?
    var options: [String]
    var isLine = false

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title { SkeletonBar(title, .caption) }
            let layout = typeSize.isAccessibilitySize && !isLine
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Metrics.choiceGap))
            layout {
                ForEach(options, id: \.self) { SkeletonBar($0, .body).frame(minHeight: Metrics.target) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A `LineRow`: a hairline with words under it.
struct SkeletonRow: View {
    var like: String

    init(_ like: String) { self.like = like }

    var body: some View {
        SkeletonBar(like, .body)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .overlay(alignment: .top) { SkeletonLine() }
    }
}

/// A `LineTextField` with nothing on it yet.
struct SkeletonField: View {
    var like: String
    var style: TextStyle
    var alignment = Alignment.leading

    var body: some View {
        VStack(spacing: 10) {
            SkeletonBar(like, style, alignment: alignment).frame(maxWidth: .infinity, minHeight: Metrics.target, alignment: alignment)
            SkeletonLine()
        }
    }
}
