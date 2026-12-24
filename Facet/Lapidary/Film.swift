import CoreGraphics
import Foundation
import simd

/// Collects light by the pixel from several threads at once, then turns it into a picture.
///
/// Every thread writes to its own rows and nobody reads until they have all finished, which is why sharing the
/// memory between them is safe.
final class Film: @unchecked Sendable {
  private let side: Int
  private let pixels: UnsafeMutablePointer<SIMD4<Float>>
  private let glow: UnsafeMutablePointer<SIMD3<Float>>

  init(side: Int) {
    self.side = side
    pixels = .allocate(capacity: side * side); pixels.initialize(repeating: .zero, count: side * side)
    glow = .allocate(capacity: side * side); glow.initialize(repeating: .zero, count: side * side)
  }
  deinit { pixels.deallocate(); glow.deallocate() }

  @inline(__always) func put(_ x: Int, _ y: Int, _ value: SIMD4<Float>, glow light: SIMD3<Float>) {
    pixels[y * side + x] = value
    glow[y * side + x] = light
  }

  /// Bright light rolls off instead of clipping, so a lamp in a face keeps its shape.
  @inline(__always) static func develop(_ light: SIMD3<Float>) -> SIMD3<Float> {
    let at = simd_clamp(light, .zero, SIMD3(repeating: 7.99)).squareRoot() * tableScale
    return table.withUnsafeBufferPointer { SIMD3($0[Int(at.x)], $0[Int(at.y)], $0[Int(at.z)]) }
  }

  /// Where bright light starts to roll off.
  static let knee: Float = 0.62
  /// Read by square root, so the shadows get most of the entries.
  private static let tableScale: Float = 1447
  private static let table: [Float] = (0..<4096).map { i in
    let x = pow((Float(i) + 0.5) / tableScale, 2)
    let linear = x < knee ? x : knee + (1 - knee) * (1 - exp(-(x - knee) / (1 - knee) * 0.75))
    let shown = pow(linear, 1 / 2.2)
    // Printed a little hard, the way a jeweller's photograph is: blacks down, whites up, the middle left alone.
    return shown + (shown * shown * (3 - 2 * shown) - shown) * 0.55
  }

  func print(glowing strength: Float) -> CGImage? {
    let halo = strength > 0 ? Halo(side: side, light: glow) : nil
    var bytes = [UInt8](repeating: 0, count: side * side * 4)
    bytes.withUnsafeMutableBufferPointer { out in
      for y in 0..<side {
        for x in 0..<side {
          let i = y * side + x
          var p = pixels[i]
          if let halo {
            let g = halo.at(x, y) * strength
            p += SIMD4(g * (1 - SIMD3(p.x, p.y, p.z) * 0.8), 0)
            p.w = min(1, max(p.w, simd_reduce_max(g)))
          }
          // A little noise in the last bit keeps long dark gradients from breaking into bands.
          let noise = p.w > 0 ? (Float((x &* 73 &+ y &* 151 &+ (x &* y) &* 7) & 63) / 64 - 0.5) : 0
          let v = simd_clamp(p * 255 + 0.5 + SIMD4(noise, noise, noise, 0), .zero, SIMD4(repeating: 255))
          let a = v.w
          out[i * 4] = UInt8(min(v.x, a)); out[i * 4 + 1] = UInt8(min(v.y, a)); out[i * 4 + 2] = UInt8(min(v.z, a)); out[i * 4 + 3] = UInt8(a)
        }
      }
    }
    return Self.picture(bytes, side: side)
  }

  /// Wraps finished bytes, already multiplied by their opacity, as an image.
  static func picture(_ bytes: [UInt8], side: Int) -> CGImage? { picture(Data(bytes), side: side, row: side * 4) }

  static func picture(_ bytes: Data, side: Int, row: Int) -> CGImage? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: bytes as CFData) else { return nil }
    return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: space,
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }
}

/// The bloom a bright flash leaves in a lens: the overexposed light, shrunk, blurred and laid back over the picture.
private struct Halo {
  private let small: Int, step: Float
  private var cells: [SIMD3<Float>]

  init(side: Int, light: UnsafeMutablePointer<SIMD3<Float>>) {
    let n = 72
    small = n; step = Float(n) / Float(side)
    cells = [SIMD3<Float>](repeating: .zero, count: n * n)
    var hits = [Float](repeating: 0, count: n * n)
    for y in 0..<side { for x in 0..<side {
      let i = min(n - 1, Int(Float(y) * step)) * n + min(n - 1, Int(Float(x) * step))
      cells[i] += light[y * side + x]; hits[i] += 1
    } }
    for i in cells.indices { cells[i] /= max(1, hits[i]) }
    let tight = Halo.blur(cells, n, 1), wide = Halo.blur(Halo.blur(tight, n, 4), n, 4)
    cells = zip(tight, wide).map { $0 * 0.10 + $1 * 0.20 }
  }

  private static func blur(_ source: [SIMD3<Float>], _ n: Int, _ r: Int) -> [SIMD3<Float>] {
    func pass(_ s: [SIMD3<Float>], _ dx: Int, _ dy: Int) -> [SIMD3<Float>] {
      (0..<n * n).map { i in
        let x = i % n, y = i / n
        var sum = SIMD3<Float>.zero, total: Float = 0
        for k in -r...r {
          let a = x + dx * k, b = y + dy * k
          let w = Float(r + 1 - abs(k)); total += w
          if a >= 0, b >= 0, a < n, b < n { sum += s[b * n + a] * w }
        }
        return sum / total
      }
    }
    return pass(pass(source, 1, 0), 0, 1)
  }

  func at(_ x: Int, _ y: Int) -> SIMD3<Float> {
    let u = max(0, min(Float(small) - 1.001, (Float(x) + 0.5) * step - 0.5)), v = max(0, min(Float(small) - 1.001, (Float(y) + 0.5) * step - 0.5))
    let ix = Int(u), iy = Int(v), fx = u - Float(ix), fy = v - Float(iy), i = iy * small + ix
    let top = cells[i] + (cells[i + 1] - cells[i]) * fx, low = cells[i + small] + (cells[i + small + 1] - cells[i + small]) * fx
    return top + (low - top) * fy
  }
}
