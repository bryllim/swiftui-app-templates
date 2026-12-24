import SwiftUI

/// Records lying on top of one another, seen from the side. Every disc stands for the same length of time, and what is left
/// over is a thinner one, so the height of a colour is exactly the time spent on it.
struct DiscStack: View {
    var discs: [ListeningMonth.Disc]
    var picked: Album.ID?
    var width: CGFloat
    var height: CGFloat
    var pick: (Album.ID) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    /// The height of a circle as part of its width, as the eye sees it from a little above.
    nonisolated static let tilt: CGFloat = 0.15
    private static let gap: CGFloat = 1.5
    /// The thickness of a whole disc.
    private static let whole: CGFloat = 8.5

    private struct Slice: Identifiable {
        var id: String
        var album: Album
        var thickness: CGFloat
        /// Nobody stacks records perfectly.
        var shove: CGFloat
    }

    /// How many minutes one disc stands for: the shortest round number that lets the stack fit.
    static func minutes(_ discs: [ListeningMonth.Disc], within height: CGFloat) -> Int {
        let choices = [5, 10, 15, 20, 30, 60, 120, 240, 480]
        return choices.first { minutes in
            discs.reduce(0) { $0 + CGFloat(max(($1.seconds / Double(minutes * 60)).rounded(.up), 1)) } * (whole + gap) <= height
        } ?? 960
    }

    /// From the top down: the least played first.
    private var slices: [Slice] {
        let unit = Double(Self.minutes(discs, within: height) * 60)
        var slices: [Slice] = []
        for disc in discs {
            var left = disc.seconds / unit, number = 0
            while left > 0.02 {
                let part = min(left, 1), turn = Double(slices.count * 2 + 1) * 2.4
                slices.append(Slice(id: "\(disc.id) \(number)", album: disc.album, thickness: max(Self.whole * part, 2), shove: sin(turn) * 1.6))
                left -= part
                number += 1
            }
        }
        return slices.reversed()
    }

    var body: some View {
        let slices = slices, arc = width * Self.tilt
        VStack(spacing: Self.gap) {
            ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                Slab(tint: slice.album.pressing, thickness: slice.thickness, arc: arc, isTop: index == 0)
                    .frame(width: width, height: slice.thickness)
                    .offset(x: slice.shove + (picked == slice.album.id ? width * 0.10 : 0))
                    .opacity(picked == nil || picked == slice.album.id ? 1 : 0.30)
                    // What is above lies on what is below.
                    .zIndex(Double(-index))
            }
        }
        .padding(.top, arc / 2)
        .background(alignment: .bottom) { ground(arc) }
        .animation(environment.motion(Motion.settle), value: picked)
        .overlay(alignment: .bottom) { touch.offset(y: arc / 4) }
        .accessibilityElement(children: .contain)
    }

    /// The light that has come down through all of them, and the dark right underneath.
    @ViewBuilder private func ground(_ arc: CGFloat) -> some View {
        if let last = discs.first {
            Ellipse().fill(last.album.pressing.tint.lit(palette.isNight ? 0.6 : 0.9)).frame(width: width * 1.10, height: arc * 1.7).blur(radius: 20)
                .opacity(palette.isNight ? 0.36 : 0.44).offset(x: width * 0.05, y: arc * 0.80)
            Ellipse().fill(.black.opacity(palette.isNight ? 0.6 : 0.20)).frame(width: width * 0.99, height: arc).blur(radius: 4).offset(x: 3, y: arc * 0.56)
        }
    }

    /// A finger is wider than a disc, so a whole colour is one place to touch.
    private var touch: some View {
        let unit = Double(Self.minutes(discs, within: height) * 60)
        return VStack(spacing: 0) {
            ForEach(discs.reversed()) { disc in
                Color.clear.contentShape(.rect)
                    .frame(width: width, height: max((disc.seconds / unit).rounded(.up), 1) * (Self.whole + Self.gap))
                    .onTapGesture { pick(disc.id) }
                    .accessibilityElement()
                    .accessibilityLabel("\(disc.album.title), \(disc.seconds.shortDuration)")
                    .accessibilityAddTraits(picked == disc.id ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { pick(disc.id) }
            }
        }
    }
}

/// One disc from the side. Light goes in all round and comes out at the edge, so the edge is where a record's colour is
/// strongest: bright at both ends, with the lamp's reflection a third of the way along.
private struct Slab: View {
    var tint: Colourway
    var thickness: CGFloat
    var arc: CGFloat
    var isTop: Bool

    @Environment(\.palette) private var palette

    var body: some View {
        let base = tint.tint, other = tint.second ?? tint.tint, isNight = palette.isNight
        ZStack(alignment: .top) {
            Flank(arc: arc).fill(LinearGradient(stops: [
                .init(color: base.lit(isNight ? 0.95 : 1.12), location: 0), .init(color: base.lit(isNight ? 0.50 : 0.82), location: 0.10),
                .init(color: base.lit(isNight ? 0.86 : 1.06), location: 0.30), .init(color: other.lit(isNight ? 0.52 : 0.84), location: 0.62),
                .init(color: other.lit(isNight ? 0.30 : 0.62), location: 0.92), .init(color: other.lit(isNight ? 0.72 : 1.0), location: 1)
            ], startPoint: .leading, endPoint: .trailing))
            // The edge is rounded: the upper half faces the lamp and the lower half faces the table.
            Flank(arc: arc).fill(LinearGradient(colors: [.black.opacity(0), .black.opacity(isNight ? 0.42 : 0.26)], startPoint: .init(x: 0.5, y: 0.3), endPoint: .bottom))
                .mask { Brim(arc: arc).stroke(lineWidth: thickness * 0.9).offset(y: thickness * 0.95).frame(height: 1).frame(maxHeight: .infinity, alignment: .top) }
            Flank(arc: arc).fill(LinearGradient(stops: [.init(color: .clear, location: 0.16), .init(color: .white.opacity(isNight ? 0.34 : 0.55), location: 0.25), .init(color: .clear, location: 0.36)],
                                                startPoint: .leading, endPoint: .trailing))
            Brim(arc: arc).stroke(LinearGradient(stops: [.init(color: .white.opacity(0.10), location: 0), .init(color: .white.opacity(isNight ? 0.60 : 0.95), location: 0.26), .init(color: .white.opacity(0.10), location: 0.8)],
                                                 startPoint: .leading, endPoint: .trailing), lineWidth: 0.7).frame(height: 1)
        }
        .overlay(alignment: .top) { if isTop { face } }
    }

    private var face: some View {
        let base = tint.tint, isNight = palette.isNight
        return ZStack {
            Ellipse().fill(LinearGradient(colors: [base.lit(isNight ? 0.86 : 1.1), base.lit(isNight ? 0.30 : 0.74)], startPoint: .topLeading, endPoint: .bottomTrailing))
            ForEach([0.92, 0.80, 0.66, 0.52], id: \.self) { ring in
                Ellipse().strokeBorder(.black.opacity(0.14), lineWidth: 0.6).scaleEffect(ring)
            }
            // The lamp lies across the grooves as two opposite fans, as on every record here.
            Ellipse().fill(AngularGradient(stops: [.init(color: .clear, location: 0.04), .init(color: .white.opacity(isNight ? 0.30 : 0.6), location: 0.10), .init(color: .clear, location: 0.17),
                                                   .init(color: .clear, location: 0.54), .init(color: .white.opacity(isNight ? 0.36 : 0.6), location: 0.60), .init(color: .clear, location: 0.67)], center: .center))
            Ellipse().strokeBorder(LinearGradient(colors: [.white.opacity(isNight ? 0.6 : 0.95), .white.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
            Ellipse().fill(Color(white: isNight ? 0.60 : 0.96)).scaleEffect(0.33)
            Ellipse().fill(.black.opacity(0.75)).scaleEffect(0.022)
        }
        .frame(height: arc).offset(y: -arc / 2)
    }
}

/// The near half of a cylinder's side: straight at both ends, bowed downwards above and below.
private struct Flank: Shape {
    var arc: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addLines(Brim.points(across: rect, at: rect.minY, arc: arc) + Brim.points(across: rect, at: rect.maxY, arc: arc).reversed())
            path.closeSubpath()
        }
    }
}

/// The near half of an ellipse, from one side to the other.
private struct Brim: Shape {
    var arc: CGFloat

    func path(in rect: CGRect) -> Path { Path { $0.addLines(Self.points(across: rect, at: rect.minY, arc: arc)) } }

    static func points(across rect: CGRect, at height: CGFloat, arc: CGFloat) -> [CGPoint] {
        (0...40).map { step in
            let angle = Double.pi * (1 - Double(step) / 40)
            return CGPoint(x: rect.midX + cos(angle) * rect.width / 2, y: height + sin(angle) * arc / 2)
        }
    }
}

/// The whole stack as one shape, for before it is known what is in it.
struct StackOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let arc = rect.width * DiscStack.tilt
        return Path { path in
            path.addEllipse(in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: arc))
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + arc / 2))
            path.addLines([CGPoint(x: rect.minX, y: rect.minY + arc / 2)] + Brim.points(across: rect, at: rect.maxY, arc: arc) + [CGPoint(x: rect.maxX, y: rect.minY + arc / 2)])
        }
    }
}

extension Colourway.Tint {
    /// The colour with some amount of light behind it, as the screen shows it.
    func lit(_ amount: Double) -> Color {
        func channel(_ value: Double) -> Double { min(pow(max(value, 0.004), 1 / 2.2) * amount, 1) }
        return Color(.sRGB, red: channel(red), green: channel(green), blue: channel(blue))
    }
}
