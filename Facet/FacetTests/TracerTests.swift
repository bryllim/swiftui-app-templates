import CoreGraphics
import Lapidary
import simd
import Testing

/// The stones are traced twice over: on the graphics processor, and on the processor where there is no Metal. A person
/// must not be able to tell which.
struct TracerTests {
    static let hasMetal = MetalTracer.prepare() != nil

    struct Pose: Sendable, CustomTestStringConvertible {
        var testDescription: String
        var shot: Shot
        var ground: Float
    }

    static let poses: [Pose] = {
        func turn(_ degrees: Float, _ axis: SIMD3<Float>) -> simd_quatf { simd_quatf(angle: degrees * .pi / 180, axis: axis) }
        let resting = turn(-8, [0, 0, 1]) * turn(-28, [1, 0, 0]) * turn(12, [0, 0, 1])
        return [
            Pose(testDescription: "half cut, dark", shot: Shot(stone: Stone(cut: .round, progress: 0.47, seed: 5), turn: resting, room: .black), ground: 0),
            Pose(testDescription: "finished, turned", shot: Shot(stone: Stone(cut: .emerald, progress: 1, seed: 3), turn: turn(35, [0, 1, 0]) * resting, room: .white), ground: 0.96),
            Pose(testDescription: "rough smoke", shot: Shot(stone: Stone(cut: .kite, body: .smoke, progress: 0, seed: 9), turn: resting, room: .white), ground: 0.96),
            Pose(testDescription: "split", shot: Shot(stone: Stone(cut: .round, progress: 1, seed: 5, split: 0.34), turn: resting, room: .black), ground: 0)
        ]
    }()

    @Test(.enabled(if: hasMetal, "there is no Metal device here"), arguments: poses)
    func bothTracersMakeTheSamePicture(pose: Pose) async throws {
        let tracer = try #require(MetalTracer.prepare())
        let slow = try #require(pose.shot.image(side: 200, samples: 12))
        let fast = try #require(await tracer.picture(pose.shot, side: 200, samples: 12, ground: pose.ground)?.stone)
        let (a, b) = (try Self.bytes(slow), try Self.bytes(fast))
        let gaps = zip(a, b).map { abs(Int($0) - Int($1)) }
        // In levels of 256. Rounding differs between the two, so an odd ray leaves by another face.
        #expect(Double(gaps.reduce(0, +)) / Double(gaps.count) < 0.6)
        #expect(Double(gaps.count { $0 > 24 }) / Double(gaps.count) < 0.002)
        #expect(a.contains { $0 > 60 }, "both could agree on an empty picture")
    }

    private static func bytes(_ image: CGImage) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                                 space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bytes
    }
}
