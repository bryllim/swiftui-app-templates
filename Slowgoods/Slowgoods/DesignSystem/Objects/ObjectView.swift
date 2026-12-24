import LatheStudio
import SwiftUI

/// A photograph laid out by its frame. Its shadow hangs over the edges.
struct PhotographView: View {
    let photograph: Photograph

    var body: some View {
        let margin = photograph.margin * 2
        Color.clear
            .frame(width: photograph.size.width, height: photograph.size.height)
            .overlay {
                Image(decorative: photograph.image, scale: 1)
                    .resizable()
                    .frame(width: photograph.size.width + margin, height: photograph.size.height + margin)
            }
            .allowsHitTesting(false)
    }
}

/// The pale shape that stands where a photograph is about to be.
struct OutlineView: View {
    let request: PhotoRequest
    @State private var drawn: Photograph?

    var body: some View {
        ZStack {
            if let outline = Darkroom.finished(request.outline) ?? drawn {
                Image(decorative: outline.image, scale: 1).resizable().renderingMode(.template).foregroundStyle(.pale)
            }
        }
        .frame(width: Double(request.width), height: Double(request.height))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: request.outline) { drawn = await Darkroom.outline(request) }
    }
}

/// An object, photographed to fit whatever space it is given. Keeps the last picture until the next one is ready.
struct ObjectView: View {
    let subject: Subject
    var yaw: Double
    var light = 0.0
    var split = 0.0
    /// Told where the object is, so it can travel from here.
    var box: FrameBox?
    @State private var shown: Photograph?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @Environment(\.isStandIn) private var isStandIn

    init(_ subject: Subject, yaw: Double = 0, light: Double = 0, split: Double = 0, box: FrameBox? = nil) {
        self.subject = subject
        self.yaw = yaw
        self.light = light
        self.split = split
        self.box = box
    }

    init(_ form: ObjectForm, _ colours: Colourway, box: FrameBox? = nil) {
        self.init(.product(form, colours), yaw: form.displayYaw, box: box)
    }

    var body: some View {
        GeometryReader { proxy in
            let request = request(proxy.size)
            // A finished picture is shown in the same frame, with no flash of white on the way back up a list.
            let photograph = isStandIn ? nil : Darkroom.finished(request) ?? shown
            ZStack {
                // The ball rolls in out of nowhere, so nothing holds its place.
                if photograph == nil, isStandIn || isProduct { OutlineView(request: request).transition(.develop) }
                if let photograph {
                    PhotographView(photograph: photograph)
                        .scaleEffect(proxy.size.width / photograph.size.width)
                        .id(ObjectIdentifier(photograph.image))
                        .transition(.develop)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .onChange(of: photograph, initial: true) { _, now in box?.photograph = now }
            .task(id: request) {
                guard !isStandIn else { return }
                if let ready = Darkroom.finished(request) { return shown = ready }
                guard proxy.size.width > 1, let new = await Darkroom.shelf.develop(request), !Task.isCancelled else { return }
                withAnimation(Motion.fade) { shown = new }
            }
        }
        .modifier(TracksFrame(box: box))
        .accessibilityHidden(true)
    }

    private var isProduct: Bool { if case .product = subject { true } else { false } }

    private func request(_ size: CGSize) -> PhotoRequest {
        var request = PhotoRequest(subject, studio: .init(scheme), yaw: yaw, light: light, size: size, scale: scale)
        request.split = Int(split * 1000)
        return request
    }
}

extension AnyTransition {
    /// The new picture comes up over the old one, which stays put until it is covered. Fading both at once would let the page show through.
    static var develop: AnyTransition {
        .asymmetric(insertion: .opacity, removal: .opacity.animation(.linear(duration: 0.08).delay(0.26)))
    }
}

extension Studio {
    init(_ scheme: ColorScheme) { self = scheme == .dark ? .night : .gallery }
}

private struct TracksFrame: ViewModifier {
    let box: FrameBox?

    func body(content: Content) -> some View {
        if let box { content.tracksFrame(box) } else { content }
    }
}
