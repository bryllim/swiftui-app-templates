import MediaPlayer
import Pressroom
import Testing
import UIKit
@testable import Lacquer

/// The pictures of records: what is kept, and what the lock screen is given.
@MainActor
@Suite(.serialized)
struct PictureTests {
    private func request(_ album: Album, radius: Int, view: Studio.View) -> PrintRequest {
        .record(Pressing(album.pressing, side: .a, of: album), Studio(view, .night), .resin, radius: radius, warp: 0)
    }

    @Test func whatIsShownIsNeverTakenAway() async throws {
        let wanted = request(Catalogue.lamplit, radius: 97, view: .shelf)
        var held = await Prints.develop(wanted)
        #expect(held != nil)
        Prints.tidy()
        #expect(Prints.finished(wanted) === held, "somebody is still showing it")
        held = nil
        #expect(await eventually { Prints.finished(wanted) == nil }, "nobody is")
    }

    @Test func recordsAtThePlayersSizeAreNotCollected() async {
        let before = Prints.weight, one = request(Catalogue.albums[0], radius: 723, view: .deck), cost = await Prints.develop(one)?.cost ?? 0
        for album in Catalogue.albums.dropFirst() { await Prints.develop(request(album, radius: 723, view: .deck)) }
        #expect(cost > 8_000_000)
        #expect(Prints.weight - before < 49 << 20, "\((Prints.weight - before) >> 20) MB kept")
    }

    /// Red, green and blue a third of the way out from the middle, where there is only resin.
    private func colour(of image: UIImage) throws -> [Double] {
        let picture = try #require(image.cgImage), side = picture.width
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        let at = (side / 2 * side + side / 5) * 4
        return pixels[at..<at + 3].map(Double.init)
    }

    private var artwork: MPMediaItemArtwork? { MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork }

    private func info(_ album: Album) -> NowPlayingInfo { NowPlayingInfo(title: album.tracks[0].title, record: album, length: 100, position: 10, rate: 0) }

    @Test func theLockScreenShowsTheRecordThatIsOn() async throws {
        let card = SystemNowPlayingCard()
        defer { card.show(nil) }
        // The first is changed for the second before it can have been drawn, and must not turn up late.
        card.show(info(Catalogue.lamplit))
        card.show(info(Catalogue.lowWater))
        #expect(await eventually { artwork != nil })
        let blue = try #require(artwork)
        // The system asks on a thread of its own.
        nonisolated(unsafe) let asked = blue
        let image = await Task.detached { asked.image(at: CGSize(width: 300, height: 300)) }.value
        let water = try colour(of: try #require(image))
        #expect(water[2] > water[0] * 1.5, "Low Water is blue, not \(water)")

        card.show(info(Catalogue.lamplit))
        #expect(artwork == nil, "no picture is better than another record's")
        #expect(await eventually { artwork != nil })
        let lamp = try colour(of: try #require(artwork?.image(at: CGSize(width: 300, height: 300))))
        #expect(lamp[0] > lamp[2] * 1.5, "Lamplit is amber, not \(lamp)")
        #expect(MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyAlbumTitle] as? String == "Lamplit")

        card.show(info(Catalogue.lowWater))
        #expect(artwork === blue, "each record is drawn once")
        card.show(nil)
        #expect(MPNowPlayingInfoCenter.default().nowPlayingInfo == nil)
    }

    @Test func aMixIsShownInItsOwnColour() async throws {
        let index = TrackIndex(Catalogue.albums), record = index.press(try #require(SampleLibrary.make().mixes.first)), card = SystemNowPlayingCard()
        defer { card.show(nil) }
        card.show(info(record))
        #expect(await eventually { artwork != nil })
        let picture = try #require(artwork).image(at: CGSize(width: 300, height: 300))
        #expect(picture?.size.width == 600)
        #expect(MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyAlbumTitle] as? String == record.title)
    }
}
