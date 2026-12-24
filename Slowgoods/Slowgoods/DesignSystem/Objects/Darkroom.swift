import CoreGraphics
import Foundation
import LatheStudio
import os

/// What stands in front of the camera.
enum Subject: Sendable, Hashable {
    case product(ObjectForm, Colourway)
    case steelBall(isDull: Bool)

    var prop: Prop {
        switch self {
        case .product(let form, let colours): form.prop(colours)
        case .steelBall(let isDull): .steelBall(isDull: isDull)
        }
    }

    /// Finishes share a shape, and the shape is the slow part.
    fileprivate enum Shape: Hashable { case product(ObjectForm), ball }
    fileprivate var shape: Shape { if case .product(let form, _) = self { .product(form) } else { .ball } }
}

/// One picture, described. Angles are whole thousandths of a radian, so that equal pictures are equal requests.
struct PhotoRequest: Sendable, Hashable {
    var subject: Subject
    var studio: Studio
    var yaw: Int
    var light: Int
    var split: Int = 0
    /// In points. The object fits this, and its shadow spills over the edge.
    var width: Int
    var height: Int
    var scale: Double
    var isTurning: Bool
    var isOutline = false

    init(_ subject: Subject, studio: Studio, yaw: Double, light: Double = 0, size: CGSize, scale: Double, isTurning: Bool = false) {
        (self.subject, self.studio, self.scale, self.isTurning) = (subject, studio, scale, isTurning)
        self.yaw = Int((yaw.truncatingRemainder(dividingBy: 2 * .pi) * 1000).rounded())
        self.light = Int((light * 1000).rounded())
        (width, height) = (max(Int(size.width), 1), max(Int(size.height), 1))
    }

    /// The outline that lies exactly under this picture. One serves day, night and every light.
    var outline: PhotoRequest {
        var outline = self
        (outline.isOutline, outline.studio, outline.light, outline.split, outline.scale) = (true, .gallery, 0, 0, min(scale, 2))
        return outline
    }

    /// Room for a shadow. An outline has none.
    var margin: Double { isOutline ? 0 : (Double(max(width, height)) * 0.3).rounded() }

    fileprivate var shot: Shot {
        Shot(studio: studio, yaw: Float(yaw) / 1000, light: Float(light) / 1000, frame: CGSize(width: Double(width) * scale, height: Double(height) * scale),
             margin: margin * scale, fit: isTurning ? .turning : .tight)
    }
}

/// A finished picture and where things are in it, in points.
struct Photograph: Sendable, Equatable {
    let image: CGImage
    let size: CGSize
    let margin: Double
    /// The object itself, inside the frame.
    let object: CGRect

    static func == (a: Photograph, b: Photograph) -> Bool { a.image === b.image }
}

/// Takes the pictures and keeps them. Scrolling only ever shows finished images; the work happens here, off the main thread.
actor Darkroom {
    /// For pages and lists.
    static let shelf = Darkroom()
    /// For whatever is under a finger, so it never waits behind a list.
    static let table = Darkroom()

    private final class Entry {
        let photograph: Photograph
        init(_ photograph: Photograph) { self.photograph = photograph }
    }

    private final class Key: NSObject {
        let request: PhotoRequest
        init(_ request: PhotoRequest) { self.request = request }
        override var hash: Int { request.hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? Key)?.request == request }
    }

    /// `NSCache` is safe from any thread but does not say so to the compiler.
    private struct Shelf: @unchecked Sendable {
        let cache = NSCache<Key, Entry>()
        init() { cache.totalCostLimit = 160 << 20 }
    }

    private static let prints = Shelf()
    private static let models = OSAllocatedUnfairLock<[Subject.Shape: Model]>(initialState: [:])

    /// The picture, if it has already been taken.
    nonisolated static func finished(_ request: PhotoRequest) -> Photograph? {
        prints.cache.object(forKey: Key(request))?.photograph
    }

    /// Draws the outline a picture will fill. Takes milliseconds and waits behind nobody, so a page can stand on these while its pictures are taken.
    nonisolated static func outline(_ request: PhotoRequest) async -> Photograph? {
        let request = request.outline
        if let done = finished(request) { return done }
        guard let image = Silhouette.image(of: request.subject.prop, in: request.shot) else { return nil }
        let size = CGSize(width: request.width, height: request.height)
        let outline = Photograph(image: image, size: size, margin: 0, object: CGRect(origin: .zero, size: size))
        prints.cache.setObject(Entry(outline), forKey: Key(request), cost: image.bytesPerRow * image.height)
        return outline
    }

    /// Takes the picture, or gives nil if nobody is waiting for it any more.
    func develop(_ request: PhotoRequest, keeping isKept: Bool = true) -> Photograph? {
        if let done = Self.finished(request) { return done }
        guard !Task.isCancelled else { return nil }
        let prop = request.subject.prop
        let model = Self.model(request.subject.shape, prop)
        let shot = request.shot
        guard let image = model.photograph(shot, materials: prop.materials, split: Float(request.split) / 1000) else { return nil }
        let box = model.outline(in: shot), scale = request.scale
        let photograph = Photograph(image: image, size: CGSize(width: request.width, height: request.height), margin: request.margin,
                                    object: CGRect(x: box.minX / scale, y: box.minY / scale, width: box.width / scale, height: box.height / scale))
        if isKept { Self.prints.cache.setObject(Entry(photograph), forKey: Key(request), cost: image.bytesPerRow * image.height) }
        return photograph
    }

    private static func model(_ shape: Subject.Shape, _ prop: Prop) -> Model {
        if let model = models.withLock({ $0[shape] }) { return model }
        // Two darkrooms may both build one. That costs a moment, where holding the lock would stall the other.
        let model = Model(prop)
        models.withLock { $0[shape] = model }
        return model
    }
}
