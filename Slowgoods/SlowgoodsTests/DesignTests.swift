import LatheStudio
import SwiftUI
import Testing
@testable import Slowgoods

struct TypefaceTests {
    @MainActor @Test func theFaceIsRegistered() {
        #expect(Typeface.register())
        #expect((CTFontCopyPostScriptName(Typeface.ctFont(.display, size: 20)) as String).hasPrefix("InstrumentSans"))
    }

    @MainActor @Test func theWidthAxisReallyNarrows() {
        func width(_ axis: Double) -> Double {
            var style = TypeStyle.word
            style.width = axis
            let font = Typeface.ctFont(style, size: 40)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Household", attributes: [.init(kCTFontAttributeName as String): font]))
            return CTLineGetTypographicBounds(line, nil, nil, nil)
        }
        #expect(width(75) < width(100) * 0.92)
    }
}

struct ContrastTests {
    @Test(arguments: [ColorScheme.light, .dark]) func textIsReadable(scheme: ColorScheme) {
        let pairs: [(String, Tone, Tone)] = [("type", .type, .ground), ("soft type", .typeSoft, .ground), ("button", .ground, .type)]
        for (name, text, ground) in pairs {
            let (x, y) = (text.seen(on: ground, scheme).luminance, ground.rgb(scheme).luminance)
            let ratio = (max(x, y) + 0.05) / (min(x, y) + 0.05)
            #expect(ratio >= 4.5, "\(name): \(ratio)")
        }
    }
}

struct SVGPathTests {
    @Test func absoluteAndRelativeLinesAgree() {
        #expect(SVGPath.parse("M2 2L10 2L10 8Z").boundingRect == SVGPath.parse("m2,2 8,0 v6z").boundingRect)
    }

    @Test func numbersMayRunTogether() {
        #expect(SVGPath.parse("M.5.5L-3-4").boundingRect == CGRect(x: -3, y: -4, width: 3.5, height: 4.5))
    }

    @Test func aHalfCircleArcReachesItsRadius() {
        let box = SVGPath.parse("M0 10A10 10 0 0 1 20 10").boundingRect
        #expect(abs(box.width - 20) < 0.05)
        #expect(abs(box.height - 10) < 0.05)
    }

    @Test(arguments: Icon.allCases) func everyIconStaysOnTheGrid(icon: Icon) {
        let box = icon.path.boundingRect
        #expect(!icon.path.isEmpty)
        #expect(CGRect(x: 0.5, y: 0.5, width: 23, height: 23).contains(box), "\(icon): \(box)")
    }
}

struct ObjectTests {
    @Test(arguments: ObjectForm.allCases) func objectsStayInFrameAtEveryAngle(form: ObjectForm) {
        let model = Model(form.prop(Colourway(main: .chalk, accent: .oak)))
        let size = CGSize(width: 340, height: 312)
        for step in 0..<12 {
            let shot = Shot(studio: .gallery, yaw: Float(step) * .pi / 6, light: 0, frame: size, margin: 40, fit: .turning)
            let box = model.outline(in: shot)
            #expect(CGRect(origin: .zero, size: size).insetBy(dx: -1, dy: -1).contains(box), "\(form) at \(step * 30): \(box)")
        }
    }

    /// The object may stand over the empty top of its name's box, never over the letters.
    @MainActor @Test(arguments: Catalogue.seed.products) func everyObjectClearsItsName(product: Product) throws {
        #expect(Typeface.register())
        let font = Typeface.ctFont(.display, size: TypeStyle.display.size)
        for word in product.name.split(separator: " ") {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(word), attributes: [.init(kCTFontAttributeName as String): font]))
            let empty = CTFontGetAscent(font) - CTLineGetBoundsWithOptions(line, .useGlyphPathBounds).maxY
            #expect(empty >= ProductScreen.lift + 3, "\(word) in \(product.name) has \(empty) points above it")
        }
    }

    @Test(arguments: ObjectForm.allCases) func anOutlineLiesUnderItsPicture(form: ObjectForm) async throws {
        let request = PhotoRequest(.product(form, Colourway(main: .chalk, accent: .oak)), studio: .gallery, yaw: form.displayYaw, size: CGSize(width: 90, height: 90), scale: 1)
        let photograph = try #require(await Darkroom.shelf.develop(request, keeping: false)), outline = try #require(await Darkroom.outline(request))
        let data = try #require(outline.image.dataProvider?.data as Data?), row = outline.image.bytesPerRow
        var box = CGRect.null
        for y in 0..<outline.image.height { for x in 0..<outline.image.width where data[y * row + x * 4 + 3] > 20 { box = box.union(CGRect(x: x, y: y, width: 1, height: 1)) } }
        let object = photograph.object
        #expect(abs(box.minX - object.minX) < 2 && abs(box.maxX - object.maxX) < 2 && abs(box.minY - object.minY) < 2 && abs(box.maxY - object.maxY) < 2, "\(box) against \(object)")
    }

    @Test(arguments: [Studio.gallery, .night]) func aPictureHasItsObjectInTheMiddleAndNothingAtTheEdge(studio: Studio) async throws {
        let request = PhotoRequest(.steelBall(isDull: false), studio: studio, yaw: 0, size: CGSize(width: 40, height: 40), scale: 1)
        let photograph = try #require(await Darkroom.shelf.develop(request))
        let image = photograph.image, data = try #require(image.dataProvider?.data as Data?)
        func alpha(_ x: Int, _ y: Int) -> UInt8 { data[y * image.bytesPerRow + x * 4 + 3] }
        #expect(alpha(image.width / 2, image.height / 2) == 255)
        #expect((0..<image.width).allSatisfy { alpha($0, 0) <= 1 && alpha($0, image.height - 1) <= 1 })
        #expect(Darkroom.finished(request) == photograph, "A finished picture is kept")
    }

    @Test func aFullTurnIsTheSamePicture() {
        func request(_ yaw: Double) -> PhotoRequest {
            PhotoRequest(.steelBall(isDull: false), studio: .gallery, yaw: yaw, size: CGSize(width: 40, height: 40), scale: 2)
        }
        #expect(request(0.5) == request(0.5 + 2 * .pi))
        #expect(request(0.5) != request(0.6))
    }
}

struct CatalogueTests {
    private let catalogue = Catalogue.seed

    @Test func theSeedIsConsistent() {
        #expect(catalogue.products.count == 24)
        #expect(Set(catalogue.products.map(\.id)).count == 24)
        #expect(Set(catalogue.products.map(\.form)).count == 24)
        for product in catalogue.products {
            #expect(!product.variants.isEmpty)
            #expect(Set(product.variants.map(\.id)).count == product.variants.count)
            #expect(product.stock <= product.batch, "\(product.id) has more left than were made")
            #expect(product.price > .zero)
        }
        #expect(catalogue.products.contains { $0.variants.contains(where: \.isSoldOut) })
    }

    @Test func everythingInTheLookbookIsForSale() {
        #expect(!catalogue.lookbook.isEmpty)
        #expect(Set(catalogue.lookbook).count == catalogue.lookbook.count)
        for key in catalogue.lookbook {
            #expect(catalogue.product(key.productID)?.variant(key.variantID)?.isSoldOut == false, "\(key)")
        }
    }
}

@MainActor
struct LaunchOptionsTests {
    @Test func argumentsReachTheRightScreen() {
        #expect(LaunchOptions(["app", "-screen", "bag", "-state", "empty"]).makeApp().tab == .bag)
        #expect(LaunchOptions(["app", "-state", "empty", "-screen", "product"]).makeApp().product != nil)
        #expect(LaunchOptions(["app", "-appearance", "dark"]).appearance == .dark)
        #expect(LaunchOptions(["app"]).appearance == nil)
    }
}
