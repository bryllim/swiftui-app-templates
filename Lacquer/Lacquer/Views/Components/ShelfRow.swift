import Pressroom
import SwiftUI

/// The records standing in a row, turning to face you as they come to the middle.
struct ShelfRow: View, Animatable {
    var looks: [RecordLook]
    var layout: StageLayout
    /// Which record is in the middle. Between two records it is between two whole numbers.
    var position: Double
    /// How far the middle one has been pulled down.
    var pull: CGFloat = 0
    var presence = 1.0
    /// The record that is on the deck. Its paper sleeve stands where it was.
    var taken: Int?

    @Environment(\.palette) private var palette

    nonisolated var animatableData: AnimatablePair<Double, AnimatablePair<CGFloat, Double>> {
        get { AnimatablePair(position, AnimatablePair(pull, presence)) }
        set { (position, pull, presence) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    /// Records turned this far away are off the screen or lost behind others.
    private static let reach = 6.0

    var body: some View {
        let shown = looks.indices.filter { abs(Double($0) - position) < Self.reach }
        ZStack {
            ForEach(shown.filter { $0 != taken }, id: \.self) { index in
                let stance = Stance(Double(index) - position, radius: layout.shelfRadius)
                StandingPool(look: looks[index], radius: layout.shelfRadius * stance.scale, reach: (layout.plinthFront(0) - layout.floor) * 0.86, width: max(cos(stance.turn), 0.06),
                             strength: presence * (0.28 + 0.72 * stance.front) * (1 - min(pull / 160, 0.6)), drawnRadius: layout.shelfRadius)
                    .position(x: layout.facing.x + stance.x, y: layout.floor - stance.back)
                    .zIndex(-10)
            }
            ForEach(shown, id: \.self) { index in
                let offset = Double(index) - position, stance = Stance(offset, radius: layout.shelfRadius)
                let place = CGPoint(x: layout.facing.x + stance.x, y: layout.floor - stance.back - layout.shelfRadius * stance.scale)
                let isPulled = pull > 0 && stance.front > 0.5
                if index == taken || isPulled {
                    PaperSleeve(side: layout.shelfRadius * stance.scale * 2, light: 0.42 + 0.58 * stance.front, pose: stance.pose)
                        .opacity(presence * stance.presence * (index == taken ? 1 : min(Double(pull) / 50, 1)))
                        .position(place).zIndex(-abs(offset) - 0.01)
                }
                if index != taken {
                    RecordDisc(look: looks[index], radius: layout.shelfRadius * stance.scale, drawnRadius: layout.shelfRadius, view: .shelf,
                               light: 0.42 + 0.58 * stance.front, presence: presence * stance.presence, pose: stance.pose)
                        .position(x: place.x, y: place.y + pull * stance.front)
                        .environment(\.printPriority, abs(offset) < 1.5 ? .userInitiated : .utility)
                        .zIndex(-abs(offset))
                }
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
    }
}

/// What a record lives in: white paper with a window in the middle, so that the label can be read without taking it out.
struct PaperSleeve: View {
    var side: CGFloat
    var light = 1.0
    var pose = CATransform3DIdentity

    @Environment(\.palette) private var palette

    var body: some View {
        let paper = palette.isNight ? 0.27 * light : 0.80 + 0.17 * light, shade = palette.isNight ? 0.10 * light : 0.66 + 0.16 * light
        ZStack {
            // The back sheet is cut a little higher, which leaves the way in at the top.
            Rectangle().fill(Color(white: shade * 0.80)).frame(height: side * 0.05).frame(maxHeight: .infinity, alignment: .top).offset(y: -side * 0.012)
            // The far side of the paper, seen through the window, with the near side's shadow on it.
            Circle().fill(RadialGradient(stops: [.init(color: Color(white: shade * 0.88), location: 0.76), .init(color: Color(white: shade * 0.78), location: 0.88), .init(color: Color(white: shade * 0.52), location: 1)],
                                         center: UnitPoint(x: 0.54, y: 0.56), startRadius: 0, endRadius: side * 0.21))
                .frame(width: side * 0.37, height: side * 0.37)
            WindowShape().fill(LinearGradient(colors: [Color(white: paper), Color(white: shade)], startPoint: .topLeading, endPoint: .bottomTrailing), style: FillStyle(eoFill: true))
            // The mark a record leaves in paper it has been kept in.
            Circle().strokeBorder(LinearGradient(colors: [.black.opacity(palette.isNight ? 0.34 : 0.10), .white.opacity(palette.isNight ? 0.10 : 0.7)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: max(side * 0.008, 0.75)).padding(side * 0.018)
            Rectangle().strokeBorder(.white.opacity(palette.isNight ? 0.10 * light : 0.7), lineWidth: 0.5)
        }
        .frame(width: side, height: side)
        .background {
            // Where it stands on the shelf. Paper lets no light through, so its shadow has no colour.
            EllipticalGradient(stops: [.init(color: .black.opacity(palette.isNight ? 0.60 : 0.24), location: 0.30), .init(color: .black.opacity(palette.isNight ? 0.36 : 0.12), location: 0.68), .init(color: .clear, location: 1)])
                .frame(width: side * 1.12, height: side * 0.15).offset(x: side * 0.03, y: side * 0.505)
        }
        .projectionEffect(ProjectionTransform(pose.about(side / 2)))
        .accessibilityHidden(true)
    }
}

private struct WindowShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addRect(rect)
            path.addEllipse(in: rect.insetBy(dx: rect.width * 0.32, dy: rect.height * 0.32))
        }
    }
}

/// How a record stands, from how far it is from the middle of the row.
struct Stance {
    /// To the side, in points.
    var x: CGFloat
    /// How far it is turned away, in radians.
    var turn: Double
    var scale: CGFloat
    /// How far behind the facing one it stands, as height up the screen.
    var back: CGFloat
    /// 1 when it faces you, 0 when it is one place or more away.
    var front: Double
    var presence: Double
    var pose: CATransform3D

    /// Distances and turns at whole places from the middle, for a record of radius 146.
    private static let places: [CGFloat] = [0, 146, 192, 226, 254, 278, 300]
    private static let turns: [Double] = [0, 66, 74, 79, 82, 84, 85]

    init(_ offset: Double, radius: CGFloat) {
        let far = min(abs(offset), 5.999), whole = Int(far), part = far - Double(whole), side: Double = offset < 0 ? -1 : 1
        // The first step has the most to do, so it eases; the rest follow in a line.
        let t = whole == 0 ? part * part * (3 - 2 * part) : part
        x = side * (Self.places[whole] + (Self.places[whole + 1] - Self.places[whole]) * (whole == 0 ? sin(part * .pi / 2) : part)) * radius / 146
        turn = (Self.turns[whole] + (Self.turns[whole + 1] - Self.turns[whole]) * t) * .pi / 180
        front = 1 - min(far, 1) * min(far, 1) * (3 - 2 * min(far, 1))
        scale = 0.94 + 0.06 * front
        back = (1 - front) * radius * 0.06 + max(far - 1, 0) * 1.5
        presence = 1 - min(max(far - 4.4, 0), 1)
        var space = CATransform3DIdentity
        space.m34 = -1 / (radius * 6.5)
        pose = CATransform3DRotate(space, side * turn, 0, 1, 0)
    }
}
