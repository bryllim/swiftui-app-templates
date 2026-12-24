import Pressroom
import SwiftUI

/// Everything that decides what one side of a record looks like.
struct RecordLook: Sendable, Hashable {
    var pressing: Pressing
    var label: LabelContent
    /// Marbled and two-coloured records show that they are turning, so more of them has to turn.
    var isPatterned: Bool
    /// How much light the resin sends to the eye, for choosing the colour of words laid over it.
    var brightness: Double

    init(_ album: Album, side: Side = .a) {
        pressing = Pressing(album.pressing, side: side, of: album)
        label = LabelContent(design: album.label, title: album.title, artist: album.artist, side: side, colour: album.pressing.tint)
        isPatterned = album.pressing.pattern != .plain
        let second = album.pressing.second?.brightness ?? album.pressing.tint.brightness
        brightness = (album.pressing.tint.brightness + second) / 2
    }

    /// The pictures needed to show it at a size, so they can be made before they are wanted.
    func prints(radius: Int, view: Studio.View, isNight: Bool, warp: Int = 0) -> [PrintRequest] {
        let studio = Studio(view, isNight ? .night : .day)
        func layer(_ layer: PrintRequest.Layer) -> PrintRequest { .record(pressing, studio, layer, radius: radius, warp: warp) }
        let added: [PrintRequest] = isPatterned && isNight ? [layer(.glow), layer(.gleam)] : [layer(.standing)]
        return [layer(.resin)] + added + [.label(label, diameter: Int(Float(radius * 2) * Disc.label)), pool(radius: radius, view: view, isNight: isNight)]
    }

    /// The pool is soft, so a third of the detail is plenty.
    func pool(radius: Int, view: Studio.View, isNight: Bool) -> PrintRequest {
        .record(pressing, Studio(view, isNight ? .night : .day), .pool, radius: max(radius / 3, 24), warp: 0)
    }
}

/// A record as light: what it lets through from whatever is behind it, what glows inside it, and what shines off it.
///
/// It has to be drawn straight onto the room, never inside a group of its own, or there would be nothing behind it to see
/// through to. That is why fading and turning in space are done here, layer by layer, and not by the views around it.
struct RecordDisc: View {
    var look: RecordLook
    var radius: CGFloat
    /// The size the pictures are made for, when `radius` is on its way somewhere.
    var drawnRadius: CGFloat?
    var view = Studio.View.deck
    /// How far round it has gone, in degrees.
    var angle = 0.0
    /// The lamp behind it, 0 to 1.
    var light = 1.0
    var presence = 1.0
    /// Where it stands in space. Works about the middle of the record.
    var pose = CATransform3DIdentity
    var warp = 0
    /// The lamp stands behind its right side, for when the left is covered.
    var isLitFromRight = false
    /// How far it turns while a camera's shutter is open, in degrees.
    var smear = 0.0

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale

    var body: some View {
        let pixels = Int(((drawnRadius ?? radius) * scale).rounded()), side = radius * 2 * (1 + 1 / CGFloat(max(pixels, 1)))
        let studio = Studio(view, palette.isNight ? .night : .day)
        ZStack {
            layer(.resin, studio, pixels, side, turns: true).blendMode(.multiply).opacity(presence)
            if look.isPatterned, palette.isNight {
                layer(.glow, studio, pixels, side, turns: true)
                    .mask { posed(lamp(side), side) }
                    .blendMode(.plusLighter).opacity(presence * light)
                layer(.gleam, studio, pixels, side, turns: false).blendMode(.plusLighter).opacity(presence * (0.35 + 0.65 * light))
            } else {
                layer(.standing, studio, pixels, side, turns: false).blendMode(.plusLighter)
                    .opacity(presence * (palette.isNight ? light : 0.45 + 0.55 * light))
            }
            label(pixels)
            if !palette.isNight, light < 1, warp == 0 {
                // By day the room stays bright, so the record itself has to lose the light.
                posed(Circle().fill(.black.opacity((1 - light) * 0.42)).padding(side / 2 - radius).frame(width: side, height: side), side).opacity(presence)
            }
        }
        .frame(width: radius * 2, height: radius * 2)
        .accessibilityHidden(true)
    }

    /// Enough that they run together into arcs.
    private static let exposures = 22

    private func layer(_ layer: PrintRequest.Layer, _ studio: Studio, _ pixels: Int, _ side: CGFloat, turns: Bool) -> some View {
        posed(PrintView(request: .record(look.pressing, studio, layer, radius: pixels, warp: warp))
            .frame(width: side, height: side)
            .rotationEffect(.degrees(turns ? angle : 0))
            .scaleEffect(x: isLitFromRight && !turns ? -1 : 1), side)
    }

    private func posed(_ content: some View, _ side: CGFloat) -> some View {
        content.projectionEffect(ProjectionTransform(pose.about(side / 2)))
    }

    /// How the lamp's light falls off across the record. The picture for plain records has this in it already.
    private func lamp(_ side: CGFloat) -> some View {
        let reach = Press.lampReach
        let stops = (0...12).map { step in
            let distance = Double(step) / 12 * 2.2 / reach
            return Gradient.Stop(color: .black.opacity(0.10 + 0.80 * exp(-distance * distance)), location: Double(step) / 12)
        }
        return RadialGradient(stops: stops, center: UnitPoint(x: 0.5 + Press.lampCentre.x / 2, y: 0.5 + Press.lampCentre.y / 2),
                              startRadius: 0, endRadius: side / 2 * 2.2)
            .frame(width: side, height: side)
    }

    private func label(_ pixels: Int) -> some View {
        let size = radius * 2 * CGFloat(Disc.label), request = PrintRequest.label(look.label, diameter: Int(Float(pixels * 2) * Disc.label))
        let lit = palette.isNight ? 0.30 + 0.52 * light : 1.0
        return ZStack {
            if smear > 0 {
                // Several faint labels, each a little further round, are what a slow shutter would have caught.
                ForEach(0..<Self.exposures, id: \.self) { step in
                    PrintView(request: request).rotationEffect(.degrees(angle - smear * Double(step) / Double(Self.exposures - 1))).opacity(step == 0 ? 1 : 1 / Double(step + 1))
                }
            } else {
                PrintView(request: request).rotationEffect(.degrees(angle))
            }
            // Paper is lit from the same side as everything else, however far the record has turned.
            Circle().fill(LinearGradient(colors: [.white.opacity(palette.isNight ? 0.05 : 0.07), .black.opacity(palette.isNight ? 0.40 : 0.15)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .frame(width: size, height: size)
        .colorMultiply(Color(white: lit))
        .modifier(PosedLabel(pose: pose, size: size))
        .opacity(presence)
    }
}

private struct PosedLabel: ViewModifier {
    var pose: CATransform3D
    var size: CGFloat
    func body(content: Content) -> some View { content.projectionEffect(ProjectionTransform(pose.about(size / 2))) }
}

extension CATransform3D {
    /// The same movement about a point, for views that measure from their top left corner.
    func about(_ middle: CGFloat) -> CATransform3D {
        CATransform3DConcat(CATransform3DConcat(CATransform3DMakeTranslation(-middle, -middle, 0), self), CATransform3DMakeTranslation(middle, middle, 0))
    }
}

/// The coloured light a record lets through onto whatever it lies on, seen past its edge on the side away from the lamp.
struct RecordPool: View {
    var look: RecordLook
    var radius: CGFloat
    var drawnRadius: CGFloat?
    var view = Studio.View.deck
    var strength = 1.0

    /// How far the light falls to the side, in record radii. The lamp is up and to the left.
    nonisolated static let offset = CGSize(width: 0.13, height: 0.17)

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale

    var body: some View {
        let side = radius * 2 * CGFloat(Press.poolSpread)
        PrintView(request: look.pool(radius: Int(((drawnRadius ?? radius) * scale).rounded()), view: view, isNight: palette.isNight))
            .frame(width: side, height: side)
            .blendMode(palette.isNight ? .plusLighter : .multiply)
            // Clear resin lets nearly all the lamp through, which is more than the dark needs.
            .opacity(strength * (palette.isNight ? 0.34 - 0.20 * look.brightness : 0.50))
            .accessibilityHidden(true)
    }
}

/// The same light from a record standing up: it falls forwards along the ground, away from the lamp. `position` it where the record touches.
struct StandingPool: View {
    var look: RecordLook
    var radius: CGFloat
    /// How far forward it falls.
    var reach: CGFloat
    /// How wide the record looks from here, 1 when it faces you.
    var width = 1.0
    /// How far the light goes to the right as it comes forward.
    var lean = 0.42
    var view = Studio.View.shelf
    var strength = 1.0
    var drawnRadius: CGFloat?

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale

    var body: some View {
        let side = radius * 2 * CGFloat(Press.poolSpread), middle = side / 2, depth = reach / (radius * 2)
        // Upside down, because the foot of the record is nearest its own light. Then pressed flat and leaned over.
        let fall = CGAffineTransform(a: width, b: 0, c: -lean * depth, d: -depth, tx: middle - middle * width + lean * depth * (middle + radius), ty: depth * (middle + radius))
        PrintView(request: look.pool(radius: Int(((drawnRadius ?? radius) * scale).rounded()), view: view, isNight: palette.isNight))
            .frame(width: side, height: side)
            .mask {
                LinearGradient(stops: [.init(color: .black.opacity(0.10), location: 0.10), .init(color: .black.opacity(0.62), location: 0.5),
                                       .init(color: .black, location: 0.88)], startPoint: .top, endPoint: .bottom)
            }
            .transformEffect(fall)
            .frame(width: side, height: 0, alignment: .top)
            .blendMode(palette.isNight ? .plusLighter : .multiply)
            .opacity(strength * (palette.isNight ? 0.55 : 0.95))
            .accessibilityHidden(true)
    }
}
