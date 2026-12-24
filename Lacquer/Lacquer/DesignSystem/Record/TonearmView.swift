import Pressroom
import SwiftUI

/// The arm, swung to an angle about its pivot. `position` it at the pivot.
struct TonearmView: View {
    /// Pivot to needle, in points.
    var length: CGFloat
    /// Which way it points: 90 is straight down the screen, more is towards the left.
    var heading: Angle
    /// How far off the record it is, 0 to 1. Only its shadow can show that from above.
    var lift = 0.0
    var presence = 1.0

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale

    var body: some View {
        let unit = length / Arm.length, hour: Studio.Hour = palette.isNight ? .night : .day
        let pixels = max(Int((unit * scale * 1.0).rounded(.up)), 1)
        ZStack {
            part(.arm(hour, scale: 1, isShadow: true), unit)
                .blur(radius: (4 + lift * 5) * unit)
                .offset(x: (7 + lift * 9) * unit, y: (9 + lift * 14) * unit)
                .opacity(palette.isNight ? 0.72 : 0.34 - lift * 0.10)
            part(.arm(hour, scale: pixels, isShadow: false), unit)
        }
        .opacity(presence)
        .accessibilityHidden(true)
    }

    private func part(_ request: PrintRequest, _ unit: CGFloat) -> some View {
        let size = CGSize(width: Arm.size.width * unit, height: Arm.size.height * unit)
        let pivot = CGPoint(x: Arm.pivot.x * unit, y: Arm.pivot.y * unit)
        return PrintView(request: request)
            .frame(width: size.width, height: size.height)
            .rotationEffect(heading - .degrees(90), anchor: UnitPoint(x: pivot.x / size.width, y: pivot.y / size.height))
            // Puts the pivot, not the middle of the picture, where the view is placed.
            .offset(x: size.width / 2 - pivot.x, y: size.height / 2 - pivot.y)
    }
}

/// How the arm and the record sit together, whatever the size.
struct DeckGeometry: Equatable {
    var centre: CGPoint
    var radius: CGFloat
    var arm = Tonearm.standard

    /// The pivot is up and to the right of the record.
    private static let bearing = Angle(degrees: -40.5).radians

    var pivot: CGPoint {
        CGPoint(x: centre.x + cos(Self.bearing) * arm.reach * radius, y: centre.y + sin(Self.bearing) * arm.reach * radius)
    }

    var length: CGFloat { arm.length * radius }

    /// The heading that puts the arm at an angle from the spindle.
    func heading(_ angle: Double) -> Angle { .radians(Self.bearing + .pi - angle) }

    /// The arm's angle if its head were pulled to a point.
    func armAngle(towards point: CGPoint) -> Double {
        let heading = atan2(point.y - pivot.y, point.x - pivot.x)
        return min(max(Self.bearing + .pi - heading, arm.angle(at: SidePlan.innermost - 0.02)), arm.parked)
    }

    func needle(_ angle: Double) -> CGPoint {
        let way = heading(angle).radians
        return CGPoint(x: pivot.x + cos(way) * length, y: pivot.y + sin(way) * length)
    }
}
