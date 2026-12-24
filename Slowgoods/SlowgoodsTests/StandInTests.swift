import SwiftUI
import Testing
@testable import Slowgoods

@MainActor
struct StandInTests {
    @Test func everyScreenHasSomethingToStandInWith() {
        #expect(StandIn.look != nil)
        #expect(!StandIn.bag.lines.isEmpty)
        #expect(!StandIn.saved.isEmpty)
        #expect(!StandIn.searches.isEmpty)
        #expect(!StandIn.orders.active.isEmpty)
        #expect(!StandIn.found(by: ShopFilter()).isEmpty)
    }

    /// Two shapes with bare page between them, and the band held still across all three.
    @Test func theLightFallsOnlyOnShapes() throws {
        let view = HStack(spacing: 180) {
            Rectangle().fill(.pale).frame(width: 160, height: 40)
            Rectangle().fill(.pale).frame(width: 60, height: 40)
        }
        .standIn("Loading")
        .environment(\._accessibilityReduceMotion, true)
        let renderer = ImageRenderer(content: view)
        renderer.isOpaque = false
        let image = try #require(renderer.cgImage)
        var pixels = [UInt8](repeating: 0, count: 400 * 40 * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(data: bytes.baseAddress, width: 400, height: 40, bitsPerComponent: 8, bytesPerRow: 1600, space: space,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 400, height: 40))
        }
        func pixel(_ x: Int) -> (tone: Int, alpha: Int) { (Int(pixels[(20 * 400 + x) * 4]), Int(pixels[(20 * 400 + x) * 4 + 3])) }
        for x in stride(from: 166, to: 334, by: 8) { #expect(pixel(x).alpha == 0, "The page is lit at \(x)") }
        #expect(pixel(20).alpha == 255 && pixel(360).alpha == 255)
        #expect(pixel(360).tone > pixel(20).tone + 5, "The band should be over the second shape")
    }
}
