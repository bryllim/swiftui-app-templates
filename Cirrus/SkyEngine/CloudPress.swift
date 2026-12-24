import Foundation
import Metal
import simd

/// Makes clouds on the graphics chip, which is dozens of times cheaper than on the processor.
///
/// The work is handed over in small pieces, each waited for before the next is sent, so the chip is free to draw the
/// screen in between. No thread is held while it works.
final class CloudPress: @unchecked Sendable {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let steps: [String: MTLComputePipelineState]

    enum Trouble: Error { case noRoom, stopped }

    /// Compiles the kernels. Nil where there is no chip to use or it will not take them; the processor then does the work.
    init?() async {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? await device.makeLibrary(source: CloudKernels.source, options: nil) else { return nil }
        var steps: [String: MTLComputePipelineState] = [:]
        for name in ["rough", "fill", "look", "shadow", "sun", "soft", "glow"] {
            guard let function = library.makeFunction(name: name), let step = try? await device.makeComputePipelineState(function: function) else { return nil }
            steps[name] = step
        }
        (self.device, self.queue, self.steps) = (device, queue, steps)
    }

    // The next types mirror the structures in `CloudKernels` field for field.
    private struct Recipe {
        var bumps, stretch, shape, skin, room, picture, cells: SIMD4<Float>
        var grid, rough: SIMD4<Int32>
    }
    private struct Slice {
        var here, there, su, sv, nu, nv, iu, iv: Int32
        var fu, fv, run: Float
        var isFirst: Int32
    }
    private struct Light { var lamp, place: SIMD4<Float>; var plane: Int32 }
    private struct Patch { var part, all: Float; var plane, isFirst, isLast: Int32 }
    private struct Sparks { var a, b, c, d: SIMD4<Float>; var count, plane: Int32 }

    /// Everything one cloud needs while it is being made.
    private struct Bench {
        var recipe: Recipe
        let n: SIMD3<Int>, m: SIMD3<Int>, width: Int, height: Int
        let puffs, skeleton, slow, dim, met, count, out, shade, sums: MTLBuffer

        /// Gives the memory back at once; the driver would otherwise hold on to it for a while.
        func clear() { for buffer in [puffs, skeleton, slow, dim, met, count, out, shade, sums] { buffer.setPurgeableState(.empty) } }
    }

    // MARK: Making

    func make(_ kind: CloudKind, finish: CloudPlate.Finish, evolved: Float) async throws -> CloudPlate {
        let form = CloudForm.make(kind), bench = try bench(form, finish, evolved)
        defer { bench.clear() }
        try await run { encoder in
            encoder.setBuffer(bench.puffs, offset: 0, index: 1)
            self.dispatch("rough", MTLSize(width: bench.m.x, height: bench.m.y, depth: bench.m.z), bench, encoder)
        }
        let slab = finish == .full ? 32 : bench.n.z
        for first in stride(from: 0, to: bench.n.z, by: slab) {
            try await run { encoder in
                var first = Int32(first)
                encoder.setBytes(&first, length: 4, index: 5)
                self.dispatch("fill", MTLSize(width: bench.n.x, height: bench.n.y, depth: slab), bench, encoder)
            }
        }
        let picture = MTLSize(width: bench.width, height: bench.height, depth: 1)
        try await run { self.dispatch("look", picture, bench, $0) }

        for (i, lamp) in Lamp.keys.enumerated() {
            try await run { encoder in
                self.shadow(lamp.direction, bench, encoder)
                var light = Light(lamp: SIMD4(lamp.direction, 0), place: SIMD4(lamp.place.x, lamp.place.y, lamp.rim, 0), plane: Int32(CloudPlate.firstSun + i))
                encoder.setBytes(&light, length: MemoryLayout<Light>.stride, index: 10)
                self.dispatch("sun", picture, bench, encoder)
            }
        }
        for (plane, lights) in [(CloudPlate.above, CloudBake.sky), (CloudPlate.below, CloudBake.ground)] {
            let all = lights.reduce(0) { $0 + $1.share }
            for (i, light) in lights.enumerated() {
                try await run { encoder in
                    self.shadow(simd_normalize(light.from), bench, encoder)
                    var patch = Patch(part: light.share, all: all, plane: Int32(plane), isFirst: i == 0 ? 1 : 0, isLast: i == lights.count - 1 ? 1 : 0)
                    encoder.setBytes(&patch, length: MemoryLayout<Patch>.stride, index: 10)
                    self.dispatch("soft", picture, bench, encoder)
                }
            }
        }
        if !form.sparks.isEmpty {
            try await run { encoder in
                let at = form.sparks + Array(repeating: .zero, count: 4)
                var sparks = Sparks(a: at[0], b: at[1], c: at[2], d: at[3], count: Int32(min(form.sparks.count, 4)), plane: Int32(CloudPlate.firstSun + Lamp.keys.count))
                encoder.setBytes(&sparks, length: MemoryLayout<Sparks>.stride, index: 10)
                self.dispatch("glow", picture, bench, encoder)
            }
        }
        let maps = Store<UInt8>(copying: bench.out.contents(), count: bench.out.length)
        return CloudPlate(kind: kind, width: bench.width, height: bench.height, maps: maps, isLit: !form.sparks.isEmpty)
    }

    private func bench(_ form: CloudForm, _ finish: CloudPlate.Finish, _ evolved: Float) throws -> Bench {
        let half = CloudVolume.half, cell = finish.cell, n = CloudVolume.size(cell), m = SIMD3(n.x / 4 + 3, n.y / 4 + 3, n.z / 4 + 3)
        let w = finish.width, h = CloudPlate.height(for: w), pixels = w * h, cells = n.x * n.y * n.z, coarse = m.x * m.y * m.z
        let puffs = form.puffs.map { SIMD4($0.centre, $0.radius) }
        let recipe = Recipe(bumps: form.bumps, stretch: SIMD4(form.stretch, evolved), shape: SIMD4(form.base, form.baseSoft, form.bumpScale, form.density),
                            skin: SIMD4(form.edge, form.edgeBelow, form.bend, form.mist), room: SIMD4(half, form.torn),
                            picture: SIMD4(Float(w), Float(h), CloudPlate.wide, CloudPlate.high), cells: SIMD4(cell, cell * 4, 0, 0),
                            grid: SIMD4(Int32(n.x), Int32(n.y), Int32(n.z), Int32(bitPattern: form.seed)), rough: SIMD4(Int32(m.x), Int32(m.y), Int32(m.z), Int32(puffs.count)))
        func room(_ bytes: Int, _ options: MTLResourceOptions = .storageModePrivate) throws -> MTLBuffer {
            guard let buffer = device.makeBuffer(length: bytes, options: options) else { throw Trouble.noRoom }
            return buffer
        }
        guard let balls = device.makeBuffer(bytes: puffs, length: puffs.count * 16, options: .storageModeShared) else { throw Trouble.noRoom }
        return try Bench(recipe: recipe, n: n, m: m, width: w, height: h, puffs: balls, skeleton: room(coarse * 4), slow: room(coarse * 16), dim: room(cells * 2),
                         met: room(pixels * CloudBake.kept * 4), count: room(pixels), out: room(pixels * CloudPlate.planes(isLit: !form.sparks.isEmpty), .storageModeShared),
                         shade: room(cells * 2), sums: room(pixels * 4))
    }

    /// One shadow, slice after slice; the encoder makes each wait for the last. The steps are those of `CloudBake.shadow`.
    private func shadow(_ light: SIMD3<Float>, _ bench: Bench, _ encoder: MTLComputeCommandEncoder) {
        let walk = ShadowWalk(light: light, size: bench.n, cell: bench.recipe.cells.x)
        for k in 0..<walk.slices {
            let (here, there) = walk.offsets(k)
            var slice = Slice(here: Int32(here), there: Int32(there), su: Int32(walk.su), sv: Int32(walk.sv), nu: Int32(walk.nu), nv: Int32(walk.nv),
                              iu: Int32(walk.iu), iv: Int32(walk.iv), fu: walk.fu, fv: walk.fv, run: walk.run, isFirst: k == 0 ? 1 : 0)
            encoder.setBytes(&slice, length: MemoryLayout<Slice>.stride, index: 10)
            if k == 0 { bind("shadow", bench, encoder) }
            spread(MTLSize(width: walk.nu, height: walk.nv, depth: 1), "shadow", encoder)
        }
    }

    // MARK: Plumbing

    private func run(_ body: (MTLComputeCommandEncoder) -> Void) async throws {
        // Without a pool of its own, each finished piece would keep every buffer it used alive.
        let commands: MTLCommandBuffer? = autoreleasepool {
            guard let commands = queue.makeCommandBuffer(), let encoder = commands.makeComputeCommandEncoder() else { return nil }
            body(encoder)
            encoder.endEncoding()
            return commands
        }
        guard let commands else { throw Trouble.stopped }
        let isDone = await withCheckedContinuation { done in
            commands.addCompletedHandler { done.resume(returning: $0.status == .completed) }
            commands.commit()
        }
        guard isDone else { throw Trouble.stopped }
    }

    private func dispatch(_ name: String, _ size: MTLSize, _ bench: Bench, _ encoder: MTLComputeCommandEncoder) {
        bind(name, bench, encoder)
        spread(size, name, encoder)
    }

    private func bind(_ name: String, _ bench: Bench, _ encoder: MTLComputeCommandEncoder) {
        guard let step = steps[name] else { return }
        encoder.setComputePipelineState(step)
        var recipe = bench.recipe
        encoder.setBytes(&recipe, length: MemoryLayout<Recipe>.stride, index: 0)
        for (index, buffer) in [(2, bench.skeleton), (3, bench.slow), (4, bench.dim), (6, bench.met), (7, bench.count), (8, bench.out), (9, bench.shade), (11, bench.sums)] {
            encoder.setBuffer(buffer, offset: 0, index: index)
        }
    }

    /// Whole groups only, which every chip and the simulator can do; the kernels skip what falls outside.
    private func spread(_ size: MTLSize, _ name: String, _ encoder: MTLComputeCommandEncoder) {
        guard let step = steps[name] else { return }
        let wide = step.threadExecutionWidth, tall = size.depth > 1 ? 4 : max(step.maxTotalThreadsPerThreadgroup / wide, 1) >= 8 ? 8 : 1
        let group = MTLSize(width: wide, height: tall, depth: 1)
        encoder.dispatchThreadgroups(MTLSize(width: (size.width + wide - 1) / wide, height: (size.height + tall - 1) / tall, depth: size.depth), threadsPerThreadgroup: group)
    }
}
