import CoreGraphics
import Foundation
import Metal
import QuartzCore
import simd

/// Takes the same pictures as `Shot.image` and `Shot.cast`, on the graphics processor.
///
/// Compiling the shader takes a moment, so it is done once, away from the main thread, by `prepare`. Until it has
/// finished, and on a device without Metal, `ready` is nil and the stones are traced on the processor instead.
///
/// The device, queue and pipelines never change once made and Metal allows them to be used from any thread; what does
/// change is touched only on `line`, which is why sharing this between threads is safe.
public final class MetalTracer: @unchecked Sendable {
  static let castSide = 420, castAcross = 512
  static let glowSide = 72

  public static var ready: MetalTracer? { shelf.withLock { $0 } }
  private static let shelf = Locked<MetalTracer?>(nil)

  /// Compiles the shader if that has not been done. Returns nothing where it cannot be.
  @discardableResult
  public static func prepare() -> MetalTracer? {
    shelf.withLock { kept in
      if kept == nil { kept = MetalTracer() }
      return kept
    }
  }

  /// How a frame is taken while a stone is moving.
  public struct Pace: Sendable, Equatable {
    public var samples: Int
    /// Whether every sample is followed through the stone, or only one for each face it finds in a pixel.
    public var isFull: Bool
    /// Size of the picture against the pixels it is shown on.
    public var scale: Double

    /// From the best to the cheapest.
    public static let ladder = [Pace(samples: 4, isFull: true, scale: 1), Pace(samples: 4, isFull: false, scale: 1),
                                Pace(samples: 4, isFull: false, scale: 0.75), Pace(samples: 3, isFull: false, scale: 0.62)]
  }

  let device: MTLDevice
  let queue: MTLCommandQueue
  let pipes: Pipes
  private let maps: Maps
  /// Pictures are ordered one after another. Asking a layer for somewhere to draw can wait, so never on the main thread.
  let line = DispatchQueue(label: "facet.metal", qos: .userInteractive)
  private let stills = DispatchQueue(label: "facet.metal.stills", qos: .userInitiated)
  /// The last stone laid out. Turning it moves its faces but does not change them.
  private let laid = Locked<(stone: Stone, surfaces: [Stone.Surface])?>(nil)

  init?(source: String = Shader.source) {
    guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
          let library = try? device.makeLibrary(source: source, options: nil),
          let pipes = Pipes(device, library), let maps = Maps(device, queue) else { return nil }
    self.device = device; self.queue = queue; self.pipes = pipes; self.maps = maps
  }

  // MARK: Moving

  /// Draws a stone straight to the screen, with what it throws on the surface behind it.
  /// - Parameter done: called on some other thread with the seconds the graphics processor spent, or nil if nothing was drawn.
  public func present(_ shot: Shot, on stage: Stage, pace: Pace, ground: Float?, done: @escaping @Sendable (Double?) -> Void) {
    line.async { [self] in
      let side = max(1, Int(Double(stage.pixels) * pace.scale))
      guard let canvas = stage.canvas(for: side, tracer: self), let buffer = queue.makeCommandBuffer(), let page = stage.stone.nextDrawable() else { return done(nil) }
      let laid = lay(shot)
      expose(shot, laid, on: canvas, passes: 0..<pace.samples, of: pace.samples, isFine: false, isFull: pace.isFull, in: buffer)
      develop(canvas, samples: pace.samples, shot: shot, to: page.texture, in: buffer)
      buffer.present(page)
      if let ground, let floor = stage.cast.nextDrawable() {
        cast(shot, laid, ground: ground, on: canvas, to: floor.texture, in: buffer)
        buffer.present(floor)
      }
      buffer.addCompletedHandler { done($0.error == nil ? $0.gpuEndTime - $0.gpuStartTime : nil) }
      buffer.commit()
    }
  }

  // MARK: At rest

  public struct Print: @unchecked Sendable {
    /// Pictures are immutable once made, so handing them between threads is safe.
    public var stone: CGImage?
    public var cast: CGImage?
    /// Seconds the graphics processor spent.
    public var spent: Double
  }

  /// A finished picture with many samples to a pixel. They are taken a few at a time, so that the screen, which
  /// shares the graphics processor, is never kept waiting.
  /// - Parameter pace: takes the picture the way a moving frame would be taken, to see or time one.
  public func picture(_ shot: Shot, side: Int, samples: Int, ground: Float?, pace: Pace? = nil) async -> Print? {
    await withCheckedContinuation { continuation in
      stills.async { continuation.resume(returning: self.make(shot, side: side, samples: samples, ground: ground, pace: pace)) }
    }
  }

  private func make(_ shot: Shot, side: Int, samples: Int, ground: Float?, pace: Pace?) -> Print? {
    guard side > 0, let canvas = Canvas(device, side: side) else { return nil }
    let laid = lay(shot)
    var spent = 0.0
    func run(_ work: (MTLCommandBuffer) -> Void) -> Bool {
      guard let buffer = queue.makeCommandBuffer() else { return false }
      work(buffer); buffer.commit(); buffer.waitUntilCompleted()
      spent += buffer.gpuEndTime - buffer.gpuStartTime
      return buffer.error == nil
    }
    for first in stride(from: 0, to: samples, by: 4) {
      guard run({ expose(shot, laid, on: canvas, passes: first..<min(first + 4, samples), of: samples, isFine: pace == nil, isFull: pace?.isFull ?? true, in: $0) }) else { return nil }
    }
    guard let paper = Paper(device, side: side), let floor = Paper(device, side: Self.castSide) else { return nil }
    guard run({ buffer in
      develop(canvas, samples: samples, shot: shot, to: paper.texture, in: buffer)
      paper.fetch(in: buffer)
      if let ground { cast(shot, laid, ground: ground, on: canvas, to: floor.texture, in: buffer); floor.fetch(in: buffer) }
    }) else { return nil }
    return Print(stone: paper.image, cast: ground == nil ? nil : floor.image, spent: spent)
  }

  // MARK: The steps

  private typealias Laid = (scene: Scene, planes: MTLBuffer?, faces: MTLBuffer?)

  private func lay(_ shot: Shot) -> Laid {
    let surfaces = laid.withLock { kept in
      if let kept, kept.stone == shot.stone { return kept.surfaces }
      let surfaces = shot.stone.surfaces()
      kept = (shot.stone, surfaces)
      return surfaces
    }
    let (scene, planes, faces) = Scene.build(shot, surfaces: surfaces)
    return (scene, device.makeBuffer(bytes: planes, length: planes.count * 16), device.makeBuffer(bytes: faces, length: faces.count * 8))
  }

  /// Adds the given samples to the canvas, clearing it before the first.
  private func expose(_ shot: Shot, _ laid: Laid, on canvas: Canvas, passes: Range<Int>, of all: Int, isFine: Bool, isFull: Bool, in buffer: MTLCommandBuffer) {
    var scene = laid.scene
    scene.look.w = Shot.edge(side: canvas.side, isFine: isFine)
    scene.counts.y = Int32(canvas.side); scene.counts.z = Int32(all); scene.counts.w = Int32(passes.lowerBound)
    scene.plan = [Float(passes.count), isFull ? 1 : 0, shot.studio.dazzle, 0]
    let pass = MTLRenderPassDescriptor()
    for (i, texture) in [canvas.light, canvas.glow].enumerated() {
      pass.colorAttachments[i].texture = texture
      pass.colorAttachments[i].loadAction = passes.lowerBound == 0 ? .clear : .load
      pass.colorAttachments[i].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
    }
    guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    encoder.setRenderPipelineState(isFine ? pipes.fine : pipes.quick)
    encoder.setFragmentBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
    encoder.setFragmentBuffer(laid.planes, offset: 0, index: 1)
    encoder.setFragmentBuffer(laid.faces, offset: 0, index: 2)
    for (i, map) in maps.all(for: shot.room).enumerated() { encoder.setFragmentTexture(map, index: i) }
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }

  private func develop(_ canvas: Canvas, samples: Int, shot: Shot, to paper: MTLTexture, in buffer: MTLCommandBuffer) {
    let glows = shot.room == .black
    if glows {
      stamp(pipes.shrink, [canvas.glow], SIMD2(Float(Self.glowSide), Float(samples)), to: canvas.small[0], in: buffer)
      blur(pipes.soften, canvas.small[0], by: 1, through: canvas.small[2], to: canvas.small[1], in: buffer)
      blur(pipes.soften, canvas.small[1], by: 4, through: canvas.small[2], to: canvas.small[0], in: buffer)
      blur(pipes.soften, canvas.small[0], by: 4, through: canvas.small[2], to: canvas.small[0], in: buffer)
    }
    stamp(paper.pixelFormat == .bgra8Unorm ? pipes.developScreen : pipes.develop, [canvas.light, canvas.small[1], canvas.small[0]],
          SIMD2(Float(samples), glows ? Shot.glowStrength : 0), to: paper, in: buffer)
  }

  private func cast(_ shot: Shot, _ laid: Laid, ground: Float, on canvas: Canvas, to paper: MTLTexture, in buffer: MTLCommandBuffer) {
    if let wipe = buffer.makeBlitCommandEncoder() {
      wipe.fill(buffer: canvas.counters, range: 0..<canvas.counters.length, value: 0)
      wipe.endEncoding()
    }
    guard let encoder = buffer.makeComputeCommandEncoder() else { return }
    var scene = laid.scene
    encoder.setComputePipelineState(pipes.throwLight)
    encoder.setBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
    encoder.setBuffer(laid.planes, offset: 0, index: 1)
    encoder.setBuffer(laid.faces, offset: 0, index: 2)
    encoder.setBuffer(canvas.counters, offset: 0, index: 3)
    for (i, map) in maps.all(for: shot.room).enumerated() { encoder.setTexture(map, index: i) }
    let tile = 16
    encoder.dispatchThreadgroups(MTLSize(width: Self.castAcross / tile, height: Self.castAcross / tile, depth: 1),
                                 threadsPerThreadgroup: MTLSize(width: tile, height: tile, depth: 1))
    encoder.endEncoding()
    count(canvas, in: buffer)
    // The dark parts are averaged widely, the bright lines narrowly: a big shadow has a soft edge, a caustic does not.
    let wide = max(2, Self.castSide / 20), narrow = max(1, Self.castSide / 160)
    blur(pipes.average, canvas.shade, by: wide, through: canvas.spare, to: canvas.shade, in: buffer)
    blur(pipes.average, canvas.shade, by: wide, through: canvas.spare, to: canvas.shade, in: buffer)
    blur(pipes.average, canvas.shine, by: narrow, through: canvas.spare, to: canvas.shine, in: buffer)
    stamp(paper.pixelFormat == .bgra8Unorm ? pipes.surfaceScreen : pipes.surface, [canvas.shade, canvas.shine],
          SIMD2(ground, shot.room == .white ? 1 : 0), to: paper, in: buffer)
  }

  private func count(_ canvas: Canvas, in buffer: MTLCommandBuffer) {
    let pass = MTLRenderPassDescriptor()
    for (i, texture) in [canvas.shade, canvas.shine].enumerated() {
      pass.colorAttachments[i].texture = texture; pass.colorAttachments[i].loadAction = .dontCare
    }
    guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    var each = Shot.raysPerCell(across: Self.castAcross, side: Self.castSide)
    encoder.setRenderPipelineState(pipes.count)
    encoder.setFragmentBuffer(canvas.counters, offset: 0, index: 0)
    encoder.setFragmentBytes(&each, length: 4, index: 1)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }

  private func blur(_ pipe: MTLRenderPipelineState, _ from: MTLTexture, by radius: Int, through: MTLTexture, to: MTLTexture, in buffer: MTLCommandBuffer) {
    stamp(pipe, [from], SIMD3<Float>(1, 0, Float(radius)), to: through, in: buffer)
    stamp(pipe, [through], SIMD3<Float>(0, 1, Float(radius)), to: to, in: buffer)
  }

  /// Fills one texture from others.
  private func stamp<T>(_ pipe: MTLRenderPipelineState, _ sources: [MTLTexture], _ setting: T, to target: MTLTexture, in buffer: MTLCommandBuffer) {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target; pass.colorAttachments[0].loadAction = .dontCare
    guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    encoder.setRenderPipelineState(pipe)
    withUnsafeBytes(of: setting) { bytes in
      if let start = bytes.baseAddress { encoder.setFragmentBytes(start, length: MemoryLayout<T>.stride, index: 0) }
    }
    for (i, source) in sources.enumerated() { encoder.setFragmentTexture(source, index: i) }
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }
}
