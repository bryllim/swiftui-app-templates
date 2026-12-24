import SwiftUI

enum SheetDetent: CGFloat, Sendable, Comparable {
    case half = 0.68
    case tall = 0.95

    static func < (lhs: SheetDetent, rhs: SheetDetent) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Closes the sheet the view is in. Call it like a function. Compared by sheet, so handing down a new closure
/// on every drag frame does not redraw the content.
struct CloseSheet: Equatable {
    var sheet: UUID?
    var action: @MainActor () -> Void = {}

    static func == (lhs: CloseSheet, rhs: CloseSheet) -> Bool { lhs.sheet == rhs.sheet }

    @MainActor
    func callAsFunction() { action() }
}

extension EnvironmentValues {
    @Entry var closeSheet = CloseSheet()
    /// Goes up each time a locked sheet refuses to be dragged away, so its content can explain why.
    @Entry var sheetRefusals = 0
}

private struct SheetLockKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension View {
    /// Page margins inside a sheet. The handle already leaves room at the top.
    func sheetPage() -> some View { padding(.horizontal, 24).padding(.bottom, 20).padding(.top, 2) }

    /// Inside a sheet: stops a stray drag, scrim tap or escape from throwing work away.
    func sheetLocked(_ locked: Bool) -> some View { preference(key: SheetLockKey.self, value: locked) }

    /// Presents a sheet over this view. Drag the handle: a flick goes where it was heading, a slow
    /// drag goes to the nearest stop.
    func klangSheet<Item: Identifiable, Content: View>(
        item: Binding<Item?>, detents: @escaping (Item) -> [SheetDetent],
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        modifier(SheetHost(item: item, detents: detents, sheet: content))
    }
}

private struct SheetHost<Item: Identifiable, SheetContent: View>: ViewModifier {
    @Binding var item: Item?
    let detents: (Item) -> [SheetDetent]
    @ViewBuilder let sheet: (Item) -> SheetContent
    @Environment(\.motion) private var motion

    func body(content: Content) -> some View {
        content
            .hiddenFromVoiceOver(item != nil)
            .overlay {
                ZStack(alignment: .bottom) {
                    if let item {
                        SheetPanel(detents: detents(item).sorted(), close: { self.item = nil }) { sheet(item) }
                            .id(item.id)
                            // It slides itself in and out. The fade is for when a route is cleared from outside.
                            .transition(.asymmetric(insertion: .identity, removal: .opacity))
                    }
                }
                .animation(motion.settle, value: item == nil)
            }
    }
}

private struct SheetPanel<Content: View>: View {
    let detents: [SheetDetent]
    let close: @MainActor () -> Void
    @ViewBuilder let content: Content

    @State private var detent: SheetDetent
    @State private var drag: CGFloat = 0
    @State private var isUp = false
    @State private var identity = UUID()
    @State private var isLocked = false
    @State private var refusals = 0
    @Environment(\.motion) private var motion
    @Environment(\.palette) private var palette

    init(detents: [SheetDetent], close: @escaping @MainActor () -> Void, @ViewBuilder content: () -> Content) {
        self.detents = detents
        self.close = close
        self.content = content()
        _detent = State(initialValue: detents.first ?? .tall)
    }

    var body: some View {
        GeometryReader { proxy in
            // The keyboard arrives as bottom safe area. With it up there is no room for half measures.
            let isTyping = proxy.safeAreaInsets.bottom > 120
            let resting = proxy.size.height * (isTyping ? 0.985 : detent.rawValue)
            // Pulling up past the last stop stretches a little instead of stopping dead.
            let height = drag < 0 ? resting + min(-drag, max(proxy.size.height * 0.95 - resting, 0)) + min(-drag, 300) * 0.04 : resting

            ZStack(alignment: .bottom) {
                Color.black.opacity(isUp ? (palette.isBright ? 0.32 : 0.6) * (1 - max(0, drag) / resting * 0.7) : 0)
                    .ignoresSafeArea()
                    .onTapGesture(perform: requestClose)
                    .accessibilityHidden(true)

                VStack(spacing: 0) {
                    handle(containerHeight: proxy.size.height, resting: resting)
                    content
                        .environment(\.closeSheet, CloseSheet(sheet: identity, action: dismiss))
                        .environment(\.sheetRefusals, refusals)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                .frame(height: max(height, 0), alignment: .top)
                .background { SheetSurface() }
                .offset(y: isUp ? max(drag, 0) : proxy.size.height + proxy.safeAreaInsets.bottom)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .foregroundStyle(palette.ink.color)
        .onPreferenceChange(SheetLockKey.self) { locked in
            Task { @MainActor in isLocked = locked }
        }
        .onAppear { withAnimation(motion.settle) { isUp = true } }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, requestClose)
        .sensoryFeedback(.warning, trigger: refusals)
    }

    private func handle(containerHeight: CGFloat, resting: CGFloat) -> some View {
        Capsule().fill(palette.ink.color.opacity(0.28)).frame(width: 36, height: 4)
        .frame(maxWidth: .infinity, minHeight: 32)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .global)
                .onChanged { drag = $0.translation.height }
                .onEnded { value in
                    settle(to: resting - value.predictedEndTranslation.height, in: containerHeight)
                }
        )
        .accessibilityElement()
        .accessibilityLabel("Sheet handle")
        .accessibilityValue(detent == .tall ? "Full height" : "Half height")
        .accessibilityAdjustableAction { direction in
            withAnimation(motion.settle) {
                detent = (direction == .increment ? detents.last : detents.first) ?? detent
            }
        }
        .accessibilityAction(named: "Close", requestClose)
    }

    private func settle(to height: CGFloat, in container: CGFloat) {
        let stops = detents.map { ($0, $0.rawValue * container) }
        let nearest = stops.min { abs($0.1 - height) < abs($1.1 - height) }
        if let smallest = stops.first, height < smallest.1 * 0.55 {
            requestClose()
        } else {
            withAnimation(motion.settle) {
                drag = 0
                if let nearest { detent = nearest.0 }
            }
        }
    }

    private func requestClose() {
        if isLocked {
            refusals += 1
            withAnimation(motion.settle) { drag = 0 }
        } else {
            dismiss()
        }
    }

    private func dismiss() {
        withAnimation(motion.settle) { isUp = false } completion: { close() }
    }
}

/// One step off the ground, with a lit top edge.
private struct SheetSurface: View {
    @Environment(\.palette) private var palette

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
        shape.fill(palette.raised.color)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(palette.edge), .white.opacity(0)], startPoint: .top,
                                                  endPoint: .init(x: 0.5, y: 0.12)), lineWidth: 1)
            }
            .ignoresSafeArea(edges: .bottom)
    }
}

/// The name of a sheet and the way out of it.
struct SheetHeader: View {
    let title: String
    var closeLabel = "Close"
    var close: (() -> Void)?
    @Environment(\.closeSheet) private var closeSheet

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).type(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            IconButton(icon: .close, label: closeLabel) { if let close { close() } else { closeSheet() } }.padding(.trailing, -10)
        }
    }
}

#Preview("Sheet") {
    @Previewable @State var item: SheetRoute? = .settings
    Button("Open") { item = .settings }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .klangSheet(item: $item, detents: { _ in [.half, .tall] }) { _ in
            SheetHeader(title: "Drag the handle").padding(20)
        }
}
