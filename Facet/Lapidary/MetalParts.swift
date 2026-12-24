import CoreGraphics
import Foundation
import Metal
import QuartzCore
import simd

/// The two layers a moving stone is drawn to: the stone itself, and what it throws on the surface behind it.
public final class Stage: @unchecked Sendable {
  public let stone = CAMetalLayer(), cast = CAMetalLayer()
  /// Pixels across the picture of the stone.
  let pixels: Int
  /// Used only on the tracer's own line.
  private var canvas: Canvas?

  public init?(pixels: Int) {
    guard pixels > 0, let tracer = MetalTracer.ready else { return nil }
    self.pixels = pixels
    for (layer, side) in [(stone, pixels), (cast, MetalTracer.castSide)] {
      layer.device = tracer.device
      layer.pixelFormat = .bgra8Unorm
      layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
      layer.isOpaque = false
      layer.drawableSize = CGSize(width: side, height: side)
      layer.contentsGravity = .resize
    }
  }

  func canvas(for side: Int, tracer: MetalTracer) -> Canvas? {
    if canvas?.side != side {
      canvas = Canvas(tracer.device, side: side)
      stone.drawableSize = CGSize(width: side, height: side)
    }
    return canvas
  }
}

/// Everything that is drawn on along the way to a finished picture.
final class Canvas {
  let side: Int
  let light: MTLTexture, glow: MTLTexture, small: [MTLTexture]
  let shade: MTLTexture, shine: MTLTexture, spare: MTLTexture, counters: MTLBuffer

  init?(_ device: MTLDevice, side: Int) {
    func sheet(_ side: Int, _ format: MTLPixelFormat = .rgba16Float) -> MTLTexture? {
      let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: side, height: side, mipmapped: false)
      shape.usage = [.renderTarget, .shaderRead]; shape.storageMode = .private
      return device.makeTexture(descriptor: shape)
    }
    let cast = MetalTracer.castSide, small = (0..<3).compactMap { _ in sheet(MetalTracer.glowSide) }
    guard let light = sheet(side), let glow = sheet(side, .rg11b10Float), small.count == 3, let shade = sheet(cast), let shine = sheet(cast), let spare = sheet(cast),
          let counters = device.makeBuffer(length: cast * cast * 3 * 4, options: .storageModePrivate) else { return nil }
    self.side = side; self.light = light; self.glow = glow; self.small = small
    self.shade = shade; self.shine = shine; self.spare = spare; self.counters = counters
  }
}

/// Somewhere to print a picture that is going to be read back as an image.
struct Paper {
  let texture: MTLTexture
  private let bytes: MTLBuffer, row: Int, side: Int

  init?(_ device: MTLDevice, side: Int) {
    let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: false)
    shape.usage = [.renderTarget, .shaderRead]; shape.storageMode = .private
    self.side = side
    row = (side * 4 + 255) / 256 * 256
    guard let texture = device.makeTexture(descriptor: shape), let bytes = device.makeBuffer(length: row * side, options: .storageModeShared) else { return nil }
    self.texture = texture; self.bytes = bytes
  }

  func fetch(in buffer: MTLCommandBuffer) {
    guard let copy = buffer.makeBlitCommandEncoder() else { return }
    copy.copy(from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: side, height: side, depth: 1),
              to: bytes, destinationOffset: 0, destinationBytesPerRow: row, destinationBytesPerImage: row * side)
    copy.endEncoding()
  }

  var image: CGImage? { Film.picture(Data(bytes: bytes.contents(), count: row * side), side: side, row: row) }
}

/// The rooms and the stone's skin, as textures.
struct Maps {
  private let black: [MTLTexture], white: [MTLTexture]

  init?(_ device: MTLDevice, _ queue: MTLCommandQueue) {
    guard let buffer = queue.makeCommandBuffer(), let copy = buffer.makeBlitCommandEncoder() else { return nil }
    /// Textures live in the graphics processor's own memory, so each is filled from a buffer.
    func upload(_ values: [Float16], format: MTLPixelFormat, side: Int, depth: Int, channels: Int) -> MTLTexture? {
      let shape = MTLTextureDescriptor()
      shape.textureType = depth > 1 ? .type3D : .type2D
      shape.pixelFormat = format; shape.width = side; shape.height = side; shape.depth = depth
      shape.usage = .shaderRead; shape.storageMode = .private
      let tight = side * channels * 2, row = (tight + 255) / 256 * 256
      guard let texture = device.makeTexture(descriptor: shape), let bytes = device.makeBuffer(length: row * side * depth, options: .storageModeShared) else { return nil }
      values.withUnsafeBytes { from in
        guard let start = from.baseAddress else { return }
        for y in 0..<side * depth { bytes.contents().advanced(by: y * row).copyMemory(from: start + y * tight, byteCount: tight) }
      }
      copy.copy(from: bytes, sourceOffset: 0, sourceBytesPerRow: row, sourceBytesPerImage: row * side, sourceSize: MTLSize(width: side, height: side, depth: depth),
                to: texture, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin())
      return texture
    }
    func flat(_ map: [SIMD4<Float>], _ side: Int) -> MTLTexture? {
      upload(map.flatMap { [Float16($0.x), Float16($0.y), Float16($0.z), 0] }, format: .rgba16Float, side: side, depth: 1, channels: 4)
    }
    let skin = upload(Skin.shared.lost.map { Float16($0) }, format: .r16Float, side: Skin.side, depth: Skin.side, channels: 1)
    let rooms = [Studio.black, .white].map { [flat($0.light, Studio.side), flat($0.soft, Studio.softSide), skin].compactMap(\.self) }
    copy.endEncoding(); buffer.commit()
    guard rooms.allSatisfy({ $0.count == 3 }) else { return nil }
    (black, white) = (rooms[0], rooms[1])
  }

  /// In the order the shader's `Room` lists them.
  func all(for room: Shot.Room) -> [MTLTexture] { room == .black ? black : white }
}

/// The compiled programs.
struct Pipes {
  let fine: MTLRenderPipelineState, quick: MTLRenderPipelineState
  let shrink: MTLRenderPipelineState, soften: MTLRenderPipelineState, average: MTLRenderPipelineState, count: MTLRenderPipelineState
  let develop: MTLRenderPipelineState, developScreen: MTLRenderPipelineState, surface: MTLRenderPipelineState, surfaceScreen: MTLRenderPipelineState
  let throwLight: MTLComputePipelineState

  init?(_ device: MTLDevice, _ library: MTLLibrary) {
    /// The same text is built twice, so that neither version carries the other's branches.
    func function(_ name: String, isFine: Bool = false) throws -> MTLFunction {
      let values = MTLFunctionConstantValues()
      var isFine = isFine
      values.setConstantValue(&isFine, type: .bool, index: 0)
      return try library.makeFunction(name: name, constantValues: values)
    }
    func pipe(_ name: String, _ formats: [MTLPixelFormat] = [.rgba16Float], isFine: Bool = false, adds: Bool = false) throws -> MTLRenderPipelineState {
      let shape = MTLRenderPipelineDescriptor()
      shape.vertexFunction = try function("whole")
      shape.fragmentFunction = try function(name, isFine: isFine)
      for (i, format) in formats.enumerated() {
        guard let target = shape.colorAttachments[i] else { continue }
        target.pixelFormat = format
        target.isBlendingEnabled = adds
        target.sourceRGBBlendFactor = .one; target.destinationRGBBlendFactor = .one
        target.sourceAlphaBlendFactor = .one; target.destinationAlphaBlendFactor = .one
      }
      return try device.makeRenderPipelineState(descriptor: shape)
    }
    do {
      fine = try pipe("trace", [.rgba16Float, .rg11b10Float], isFine: true, adds: true)
      quick = try pipe("trace", [.rgba16Float, .rg11b10Float], adds: true)
      shrink = try pipe("shrink"); soften = try pipe("soften"); average = try pipe("average")
      count = try pipe("count", [.rgba16Float, .rgba16Float])
      develop = try pipe("develop", [.rgba8Unorm]); developScreen = try pipe("develop", [.bgra8Unorm])
      surface = try pipe("surface", [.rgba8Unorm]); surfaceScreen = try pipe("surface", [.bgra8Unorm])
      throwLight = try device.makeComputePipelineState(function: function("throwLight"))
    } catch {
      return nil
    }
  }
}

/// A value only one thread may touch at a time.
final class Locked<Value>: @unchecked Sendable {
  private var value: Value
  private let lock = NSLock()
  init(_ value: Value) { self.value = value }
  func withLock<Result>(_ body: (inout Value) -> Result) -> Result { lock.withLock { body(&value) } }
}
