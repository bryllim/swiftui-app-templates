import SwiftUI

struct RowAction: Identifiable {
    var title: String
    var perform: () -> Void
    var id: String { title }
}

/// Where a row that swipes open has got to.
struct RowSlide: Equatable {
    /// How far to the side it stands. Nought or less.
    private(set) var offset: CGFloat = 0
    /// Where it stood when the finger came down.
    private var from: CGFloat?

    var isOpen: Bool { offset < 0 && from == nil }

    /// - Parameter reveal: The width of what is behind it.
    mutating func drag(_ distance: CGFloat, reveal: CGFloat) {
        let start = from ?? offset
        from = start
        offset = min(max(start + distance, -reveal - 20), 0)
    }

    /// Open if the finger was going that way, closed if not.
    mutating func letGo(_ predicted: CGFloat, reveal: CGFloat) {
        let end = (from ?? offset) + predicted
        from = nil
        offset = end < -reveal / 2 ? -reveal : 0
    }

    mutating func close() { (from, offset) = (nil, 0) }
}

/// A row that slides to the left off what can be done with it. Give VoiceOver the same actions by name.
struct SwipeRow<ID: Hashable, Content: View>: View {
    var id: ID
    /// The one row that stands open. Opening another closes it.
    @Binding var open: ID?
    var actions: [RowAction]
    @ViewBuilder var content: Content

    @State private var slide = RowSlide()
    @State private var reveal: CGFloat = 150
    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics

    var body: some View {
        content
            .contentShape(.rect)
            .overlay {
                // While it is open a tap on it puts it back, and does nothing else.
                if slide.isOpen { Color.clear.contentShape(.rect).onTapGesture { settle { $0.close() } } }
            }
            .offset(x: slide.offset)
            .background(alignment: .trailing) { buttons.opacity(slide.offset < -8 ? 1 : 0).allowsHitTesting(slide.isOpen) }
            .contentShape(.rect)
            .onSidewaysDrag { drag in
                if open != id { open = id }
                slide.drag(drag.distance, reveal: reveal)
            } ended: { drag in
                // Where a flick would have carried it, so one that goes back closes it however far it was open.
                settle { $0.letGo(drag.predictedDistance, reveal: reveal) }
            }
            .onChange(of: open) { _, next in if next != id, slide.offset != 0 { settle { $0.close() } } }
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            ForEach(actions) { action in
                Button {
                    haptics?.click()
                    settle { $0.close() }
                    action.perform()
                } label: {
                    Text(action.title).textStyle(.bodyStrong).foregroundStyle(palette.text.color).fixedSize()
                        .padding(.horizontal, 14).frame(minWidth: 64, maxHeight: .infinity)
                }
                .buttonStyle(PressStyle())
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { reveal = $0 }
        .accessibilityHidden(true)
    }

    private func settle(_ change: (inout RowSlide) -> Void) { withAnimation(environment.motion(Motion.settle)) { change(&slide) } }
}
