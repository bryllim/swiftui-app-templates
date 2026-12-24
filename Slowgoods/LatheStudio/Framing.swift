import CoreGraphics
import simd

/// Where the camera stands for an object, and how the object fits a frame. Photographs and outlines share
/// this, so one lies exactly over the other.
struct Framing: Sendable {
    let lens: Lens
    let height: Float
    /// Room enough for the object at any angle.
    private let sweep: (low: V2, high: V2)

    /// The object's half width and its height, from a coarse look at it.
    static func measure(_ prop: Prop) -> (radius: Float, height: Float) {
        var low = V3(repeating: .infinity), high = V3(repeating: -.infinity)
        for vertex in Mesh(prop.parts, detail: 0.8).vertices {
            low = simd_min(low, vertex.at)
            high = simd_max(high, vertex.at)
        }
        let reach = max(abs(low.x), high.x, abs(low.z), high.z), tall = high.y
        return ((reach * reach + tall * tall / 4).squareRoot() * 1.02, tall)
    }

    init(_ mesh: Mesh, radius: Float, height: Float, pitch: Float) {
        self.height = height
        let lens = Lens(middle: V3(0, height / 2, 0), radius: radius, pitch: pitch)
        self.lens = lens
        var box = Self.bounds(mesh, lens, yaw: 0)
        for step in 1..<12 {
            let other = Self.bounds(mesh, lens, yaw: Float(step) * .pi / 6)
            box = (simd_min(box.low, other.low), simd_max(box.high, other.high))
        }
        let side = max(-box.low.x, box.high.x)
        sweep = (V2(-side, box.low.y), V2(side, box.high.y))
    }

    /// The outline's box, in units of the lens at a scale of one.
    private static func bounds(_ mesh: Mesh, _ lens: Lens, yaw: Float) -> (low: V2, high: V2) {
        let turn = Turn(yaw)
        var low = V2(repeating: .infinity), high = V2(repeating: -.infinity)
        for index in stride(from: 0, to: mesh.vertices.count, by: 3) {
            let p = lens.project(turn.apply(mesh.vertices[index].at))
            low = simd_min(low, V2(p.x, p.y))
            high = simd_max(high, V2(p.x, p.y))
        }
        return (low, high)
    }

    /// The lens set so the object fits the frame. The frame sits inside its margin.
    func lens(for shot: Shot, _ mesh: Mesh) -> Lens {
        let box = shot.fit == .turning ? sweep : Self.bounds(mesh, lens, yaw: shot.yaw)
        let size = box.high - box.low
        var lens = lens
        lens.scale = min(Float(shot.frame.width) / size.x, Float(shot.frame.height) / size.y)
        let margin = Float(shot.margin)
        lens.centre = V2(margin + Float(shot.frame.width) / 2 - (box.low.x + box.high.x) / 2 * lens.scale,
                         margin + Float(shot.frame.height) - box.high.y * lens.scale)
        return lens
    }

    /// The outline's box in a picture, in pixels from the corner of the frame.
    func outline(in shot: Shot, _ mesh: Mesh) -> CGRect {
        let box = Self.bounds(mesh, lens, yaw: shot.yaw), lens = lens(for: shot, mesh), margin = CGFloat(shot.margin)
        let low = box.low * lens.scale + lens.centre, size = (box.high - box.low) * lens.scale
        return CGRect(x: CGFloat(low.x) - margin, y: CGFloat(low.y) - margin, width: CGFloat(size.x), height: CGFloat(size.y))
    }
}
