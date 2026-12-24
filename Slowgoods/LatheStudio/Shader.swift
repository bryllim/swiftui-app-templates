import simd

/// Turns a point on a surface into a colour on screen.
struct Shader {
    let tables: RoomTables
    /// The object into the world, and the room into the world.
    let turn: Turn
    let lights: Turn
    let eye: V3
    let ground: Ground
    let lamps: [Lamp]
    /// Centimetres per pixel.
    let pixel: Float
    let hasTable: Bool
    /// Towards the key, for light wrapping round wax.
    private let keyFacing: V3
    private let lampLevel: Float

    init(tables: RoomTables, turn: Turn, lights: Turn, eye: V3, ground: Ground, lamps: [Lamp], pixel: Float, hasTable: Bool) {
        (self.tables, self.turn, self.lights, self.eye, self.ground) = (tables, turn, lights, eye, ground)
        (self.lamps, self.pixel, self.hasTable) = (lamps, pixel, hasTable)
        keyFacing = lights.apply(tables.room.key.facing)
        lampLevel = tables.room.studio == .night ? 1 : 0.6
    }

    static let warm = V3(1, 0.64, 0.33)

    /// `open` is how much key and other light gets here. `spread` is how far the surface turns within the pixel,
    /// which blurs what it reflects: without that, a highlight thinner than a pixel breaks into dots along a wire.
    func colour(_ v: Vertex, _ material: Material, open: V2, spread: Float) -> V3 {
        let surface = material.surface(v, pixel: pixel)
        let point = turn.apply(v.at)
        let view = unit(eye - point)
        var n = turn.apply(surface.normal)
        var facing = simd_dot(n, view)
        if facing < 0.02 {
            n = unit(n + view * (0.02 - facing))
            facing = 0.02
        }

        var light = V3.zero
        let edge = 1 - facing, edge2 = edge * edge, schlick = edge2 * edge2 * edge
        let ceiling = simd_max(V3(repeating: 1 - surface.rough), surface.shine)
        let fresnel = surface.shine + (ceiling - surface.shine) * (schlick * (material.kind == .brushed || material.kind == .polished ? 0.6 : 1))

        // Matt part.
        let brightest = max(surface.albedo.x, surface.albedo.y, surface.albedo.z)
        if brightest > 0 {
            let soft = surface.wrap > 0 ? unit(n + keyFacing * surface.wrap) : n
            let inRoom = lights.undo(soft)
            // Light bounces about inside pale things, so their hollows are less dark than plain shadow.
            let bounce = open.y / (1 - brightest * 0.6 * (1 - open.y))
            let arriving = tables.keyDiffuse[inRoom] * open.x + tables.restDiffuse[inRoom] * bounce
            light += surface.albedo * arriving * (1 - (fresnel.x + fresnel.y + fresnel.z) / 3)
            if surface.fuzz != .zero { light += surface.fuzz * arriving * (edge2 * 1.6) }
        }

        // Shiny part.
        let blur = 1.1 * surface.rough + spread
        let hidden = clamp01(powf(facing + open.y, 0.5 + surface.rough) - 1 + open.y)
        if surface.smear > 0 {
            let along = simd_cross(turn.apply(v.grain), n)
            var sum = V3.zero, total: Float = 0
            for step in -4...4 {
                let t = Float(step) / 4, weight = 1 - 0.8 * t * t
                sum += mirrored(unit(n + along * (t * surface.smear)), view, point, blur: blur) * weight
                total += weight
            }
            light += sum / total * fresnel * hidden
        } else {
            light += mirrored(n, view, point, blur: blur) * fresnel * hidden
        }

        if material.lume > 0, tables.room.studio == .night { light += material.colour * (material.lume * (0.6 + 0.4 * open.y)) }
        for lamp in lamps { light += glow(lamp, v, n: n, facing: facing, material: material, surface: surface) }
        return light
    }

    /// What is reflected, including the table and the shadow on it.
    @inline(__always) func mirrored(_ n: V3, _ view: V3, _ point: V3, blur: Float) -> V3 {
        let d = n * (2 * simd_dot(n, view)) - view
        var light = tables.reflection(lights.undo(d), blur: blur)
        if hasTable, d.y < -0.01 {
            let hit = turn.undo(point - d * (point.y / d.y))
            let floor = ground.light(hit.x, hit.z)
            light *= mix(1, 0.35 * floor.x + 0.65 * floor.y, smooth(0, 0.12, -d.y))
        }
        return light
    }

    private func glow(_ lamp: Lamp, _ v: Vertex, n: V3, facing: Float, material: Material, surface: Surface) -> V3 {
        let way = lamp.at - v.at, distance = simd_length(way), strength = lamp.strength * lampLevel
        if material.glow > 0 {
            // Brightest level with the bulb, falling off up and down the shade, warmer as it dims.
            let across = (way.x * way.x + way.z * way.z).squareRoot()
            let near = clamp01(powf(max(across / distance, 0.45), 1.7)) * mix(0.72, 1, facing)
            let through = V3(powf(near, 0.7), powf(near, 1.05), powf(near, 1.45))
            return material.colour * mix(V3(1, 0.86, 0.68), Self.warm, 0.25) * through * (0.52 * surface.thread * strength * material.glow)
        }
        // A shade keeps the light below it.
        guard v.at.y < lamp.at.y else { return .zero }
        let lit = max(simd_dot(turn.undo(n), way / distance), 0)
        return surface.albedo * Self.warm * (strength * 14 * lit / (distance * distance + 8)) * smooth(0, 2.5, lamp.at.y - v.at.y)
    }

    /// Camera response: straight through the middle, rolling off before white.
    @inline(__always) static func develop(_ light: V3) -> V3 {
        @inline(__always) func channel(_ x: Float) -> Float {
            let knee: Float = 0.62
            let y = x < knee ? max(x, 0) : knee + (1 - knee) * (1 - expf(-(x - knee) / (1 - knee)))
            return y <= 0.003_130_8 ? y * 12.92 : 1.055 * powf(y, 1 / 2.4) - 0.055
        }
        return V3(channel(light.x), channel(light.y), channel(light.z))
    }
}
