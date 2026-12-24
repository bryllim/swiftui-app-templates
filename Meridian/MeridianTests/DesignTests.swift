import SwiftUI
import Testing
import UIKit
@testable import Meridian

struct DesignTests {
    @Test(arguments: Typeface.allCases)
    func fontsAreReallyLoaded(face: Typeface) {
        #expect(face.isAvailable)
        #expect(UIFont(name: face.rawValue, size: 12)?.fontName == face.rawValue)
    }

    @Test func figuresShareAWidth() {
        func width(_ text: String) -> CGFloat { NSAttributedString(string: text, attributes: [.font: Typeface.medium.font(size: 40)]).size().width }
        #expect(abs(width("111") - width("888")) < 0.01)
    }

    /// The plan's ground goes from day to night by degrees, so text is measured on every step of it.
    @Test(arguments: [Palette.dark, .light])
    func textIsReadableOnEveryGround(palette: Palette) {
        let sky = stride(from: 0.0, through: 1, by: 0.1).map { palette.night.mixed(with: palette.day, by: $0) }
        for ground in sky + [palette.ground, palette.raised] {
            for text in [palette.text, palette.textQuiet] {
                let ratio = text.over(ground).contrast(against: ground)
                #expect(ratio >= 4.5, "\(ratio)")
            }
            #expect(palette.outline.over(ground).contrast(against: ground) >= 3)
        }
        #expect(palette.onFill.contrast(against: palette.fill) >= 4.5)
        #expect(palette.onSign.contrast(against: palette.sign) >= 7)
    }

    /// The words on the ruler at the foot of the screen lie on metal that shades from edge to edge.
    @Test(arguments: [Palette.dark, .light])
    func theDialsWordsAreReadable(palette: Palette) {
        for metal in [palette.metalLight, palette.metalMiddle, palette.metalShade] {
            #expect(palette.text.contrast(against: metal) >= 4.5)
        }
    }

    @Test func pigmentsMixAndClamp() {
        let black = Pigment(0x000000), white = Pigment(0xFFFFFF)
        #expect(black.mixed(with: white, by: 0.5).red == 0.5 && black.mixed(with: white, by: 7) == white)
        #expect(abs(white.contrast(against: black) - 21) < 0.01)
    }

    @Test(arguments: Icon.allCases)
    func iconsFillTheirGrid(icon: Icon) {
        let bounds = icon.path.boundingRect
        #expect(!icon.path.isEmpty)
        #expect(CGRect(x: 2, y: 2, width: 20, height: 20).insetBy(dx: -0.6, dy: -0.6).contains(bounds), "\(bounds)")
        #expect(max(bounds.width, bounds.height) >= 11)
    }

    @Test func theLaunchScreenMatchesTheFirstFrame() throws {
        for (style, palette) in [(UIUserInterfaceStyle.dark, Palette.dark), (.light, .light)] {
            let colour = try #require(UIColor(named: "LaunchGround", in: .main, compatibleWith: nil)).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
            colour.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            #expect(abs(red - palette.ground.red) < 0.005 && abs(green - palette.ground.green) < 0.005 && abs(blue - palette.ground.blue) < 0.005)
        }
    }

    @Test func pathDataIsRead() {
        #expect(SVGPath.path("M0 0 H10 V10 H0 Z").boundingRect == CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(SVGPath.path("M1.5.5L-3-4").currentPoint == CGPoint(x: -3, y: -4))
        let arc = SVGPath.path("M0 5 A5 5 0 0 1 10 5").boundingRect
        #expect(abs(arc.minY) < 0.01 && abs(arc.maxY - 5) < 0.01)
        #expect(SVGPath.path("M0 0 L10 10 L oops").currentPoint == CGPoint(x: 10, y: 10))
    }
}
