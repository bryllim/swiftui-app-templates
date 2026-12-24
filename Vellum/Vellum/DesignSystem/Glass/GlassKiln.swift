import CoreGraphics

/// The glass as two pictures: the body, and the reflections lying on it, which move a little by themselves.
struct GlassPicture: Sendable {
    let body: CGImage
    let shine: CGImage
}

/// Makes pictures of glass off the main thread, once each, and keeps the recent ones.
@MainActor
final class GlassKiln {
    static let shared = GlassKiln()

    /// In pixels over all pictures kept, about 40 MB. A month of small drops is far less than this.
    private static let room = 5_000_000

    private var kept: [GlassRecipe: GlassPicture] = [:]
    /// Least recently used first.
    private var order: [GlassRecipe] = []
    private var baking: [GlassRecipe: Task<GlassPicture?, Never>] = [:]

    /// The picture, if it's already made.
    func ready(_ recipe: GlassRecipe) -> GlassPicture? {
        guard let picture = kept[recipe] else { return nil }
        if order.last != recipe {
            order.removeAll { $0 == recipe }
            order.append(recipe)
        }
        return picture
    }

    func picture(_ recipe: GlassRecipe) async -> GlassPicture? {
        if let picture = ready(recipe) { return picture }
        if let task = baking[recipe] { return await task.value }
        let task = Task.detached(priority: .userInitiated) { GlassPainter.picture(recipe) }
        baking[recipe] = task
        let picture = await task.value
        baking[recipe] = nil
        if let picture { keep(picture, for: recipe) }
        return picture
    }

    /// For glass that is changing shape. Each picture is seen for a moment and never again, so none are kept.
    func passing(_ recipe: GlassRecipe) async -> GlassPicture? {
        if let picture = kept[recipe] { return picture }
        return await Task.detached(priority: .userInitiated) { GlassPainter.picture(recipe) }.value
    }

    private func keep(_ picture: GlassPicture, for recipe: GlassRecipe) {
        kept[recipe] = picture
        order.append(recipe)
        var used = order.reduce(0) { $0 + $1.side * $1.side * 2 }
        while used > Self.room, order.count > 1 {
            let oldest = order.removeFirst()
            kept[oldest] = nil
            used -= oldest.side * oldest.side * 2
        }
    }
}
