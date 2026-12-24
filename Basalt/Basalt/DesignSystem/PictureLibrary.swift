import Relief
import SwiftUI

/// A picture that is worked out rather than drawn, named by everything it depends on.
enum Picture: Hashable, Sendable {
    case sand(SandScene)
    case stone(StoneScene)
    /// What is left of the last ridge, as a mask.
    case crumble(CGSize)

    var scale: CGFloat {
        switch self {
        case .sand(let scene): scene.scale
        case .stone(let scene): scene.scale
        case .crumble: 1
        }
    }

    func develop() -> CGImage? {
        switch self {
        case .sand(let scene): SandPainter.picture(scene)
        case .stone(let scene): StonePainter.picture(scene)
        case .crumble(let size): SandPainter.crumble(size: size, scale: 1)
        }
    }
}

/// Makes each picture once, away from the main thread, and keeps the ones used last.
@MainActor
final class PictureLibrary {
    static let shared = PictureLibrary()

    /// Room for the four full screens of sand a session needs on the largest phone, and its stones.
    private let capacity = 84 * 1_024 * 1_024
    private var pictures: [Picture: CGImage] = [:]
    private var order: [Picture] = []
    private var making: [Picture: Task<CGImage?, Never>] = [:]

    func picture(_ key: Picture) -> CGImage? { pictures[key] }

    @discardableResult
    func develop(_ key: Picture) async -> CGImage? {
        if let picture = pictures[key] {
            touch(key)
            return picture
        }
        let task = making[key] ?? Task.detached(priority: .userInitiated) { key.develop() }
        making[key] = task
        let picture = await task.value
        making[key] = nil
        if let picture, pictures[key] == nil {
            pictures[key] = picture
            touch(key)
            trim()
        }
        return picture
    }

    private func touch(_ key: Picture) {
        order.removeAll { $0 == key }
        order.append(key)
    }

    private func trim() {
        var used = pictures.values.reduce(0) { $0 + $1.bytesPerRow * $1.height }
        while used > capacity, order.count > 1 {
            let oldest = order.removeFirst()
            if let picture = pictures.removeValue(forKey: oldest) { used -= picture.bytesPerRow * picture.height }
        }
    }
}

/// Shows a picture as soon as it has been made. When another is asked for, the first stays until the
/// second is ready and then the second fades in over it, so there is never a gap.
struct Developed: View {
    var picture: Picture
    var fade = Motion.weather

    @State private var shown: [Print] = []
    @Environment(\.self) private var environment

    private struct Print: Identifiable {
        let id: Int
        var picture: Picture
        var image: CGImage
        var isOut = false
    }

    var body: some View {
        ZStack {
            if shown.isEmpty, let ready = PictureLibrary.shared.picture(picture) {
                Image(decorative: ready, scale: picture.scale)
            }
            ForEach(shown) { print in
                Image(decorative: print.image, scale: print.picture.scale)
                    .opacity(print.isOut ? 1 : 0)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: picture) { await show(picture) }
    }

    private func show(_ next: Picture) async {
        let wasReady = PictureLibrary.shared.picture(next) != nil
        guard shown.last?.picture != next, let image = await PictureLibrary.shared.develop(next), !Task.isCancelled else { return }
        let id = (shown.last?.id ?? 0) + 1
        let isInstant = shown.isEmpty && wasReady
        shown.append(Print(id: id, picture: next, image: image, isOut: isInstant))
        guard !isInstant else { return }
        withAnimation(environment.motion(fade)) {
            if let index = shown.firstIndex(where: { $0.id == id }) { shown[index].isOut = true }
        } completion: {
            shown.removeAll { $0.id < id }
        }
    }
}
