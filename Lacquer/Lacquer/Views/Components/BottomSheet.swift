import SwiftUI

private struct SheetDismissKey: EnvironmentKey {
    static let defaultValue: @MainActor @Sendable () -> Void = {}
}

extension EnvironmentValues {
    /// Slides the surrounding sheet away. Does nothing outside a sheet.
    var dismissSheet: @MainActor @Sendable () -> Void {
        get { self[SheetDismissKey.self] }
        set { self[SheetDismissKey.self] = newValue }
    }
}

/// The app's own bottom sheet: as tall as what is on it, up to a share of the screen, with a footer that stays put.
///
/// It sits inside the safe area, so the keyboard shortens it from below and the footer stays in reach. Dragging is
/// limited to the header, which leaves the content free to scroll or to have drags of its own.
struct BottomSheet<Content: View, Footer: View>: View {
    var title: String
    var subtitle: String?
    var share: CGFloat = 0.92
    /// Called once the sheet has finished leaving.
    var onDismissed: () -> Void
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(UndoViewModel.self) private var undo: UndoViewModel?
    @State private var isShown = false
    @State private var drag: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @State private var headerHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0
    @State private var undoHeight: CGFloat = 0

    /// At the largest text sizes a pinned footer would take most of the sheet, so it scrolls with the rest.
    private var isRoomy: Bool { !environment.dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        GeometryReader { proxy in
            let height = min(contentHeight + headerHeight + (isRoomy ? footerHeight : 0) + undoHeight, proxy.size.height * share)
            ZStack(alignment: .bottom) {
                Color.black.opacity(palette.isNight ? 0.62 : 0.34)
                    .ignoresSafeArea()
                    .opacity(isShown ? 1 - Double(max(drag, 0) / max(height, 1)) * 0.7 : 0)
                    .onTapGesture(perform: dismiss)
                    .accessibilityHidden(true)
                panel
                    .frame(height: height)
                    .background(alignment: .top) { surface }
                    // Far enough to clear the home indicator as well. Upward drags give a little.
                    .offset(y: isShown ? drag > 0 ? drag : -pow(-drag, 0.6) : height + 120)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
        }
        .environment(\.dismissSheet, dismiss)
        .onAppear { withAnimation(environment.motion(Motion.carry)) { isShown = true } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, dismiss)
    }

    private var panel: some View {
        VStack(spacing: 0) {
            header
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global).onChanged { drag = $0.translation.height }.onEnded(release))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content.padding(.bottom, 24)
                    if !isRoomy { footer }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, StageLayout.margin)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                    // The first height is simply how tall the sheet is. After that it grows or shrinks to fit.
                    withAnimation(contentHeight == 0 ? nil : environment.motion(Motion.settle)) { contentHeight = height }
                }
            }
            .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .overlay(alignment: .bottom) {
                // Content slips out of sight above the footer instead of being cut by it. Laid over and not masked,
                // because a record inside a mask has nothing behind it to let light through from.
                LinearGradient(colors: [card.opacity(0), card], startPoint: .top, endPoint: .bottom).frame(height: 20).allowsHitTesting(false)
            }
            // Room is made for it, so that it covers nothing. If the sheet is already leaving, the screen behind will show it instead.
            if let undo, isShown || undoHeight > 0 {
                UndoBar(undo: undo).onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                    withAnimation(environment.motion(Motion.settle)) { undoHeight = height }
                }
            }
            if isRoomy {
                footer.padding(.horizontal, StageLayout.margin)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { footerHeight = $0 }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).type(.title).foregroundStyle(palette.ink).accessibilityAddTraits(.isHeader).fixedSize(horizontal: false, vertical: true)
                if let subtitle { Text(subtitle).type(.body).foregroundStyle(palette.quiet) }
            }
            Spacer(minLength: 8)
            IconButton(icon: .close, name: "Close", isDim: true, action: dismiss).offset(x: 10)
        }
        .padding(.horizontal, StageLayout.margin).padding(.top, 20).padding(.bottom, 12)
    }

    private var card: Color { Color(white: palette.isNight ? 0.098 : 0.985) }

    private var surface: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26)
        return shape.fill(card)
            .overlay(alignment: .top) {
                // Upward drags lift the panel a little. This keeps its foot covered.
                Rectangle().fill(card).padding(.top, 60).padding(.bottom, -200)
            }
            .overlay(alignment: .top) {
                // The lamp catching the top edge is what lifts the sheet, not a shadow.
                if palette.isNight { shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.20), .white.opacity(0)], startPoint: .top, endPoint: .bottom), lineWidth: 1).frame(height: 44) }
            }
            .ignoresSafeArea(.container, edges: .bottom)
    }

    private func release(_ value: DragGesture.Value) {
        if value.predictedEndTranslation.height > (contentHeight + headerHeight) * 0.4 { return dismiss() }
        withAnimation(environment.motion(Motion.settle)) { drag = 0 }
    }

    private func dismiss() {
        withAnimation(environment.motion(Motion.carry), completionCriteria: .logicallyComplete) { isShown = false } completion: { onDismissed() }
    }
}

extension BottomSheet where Footer == EmptyView {
    init(title: String, subtitle: String? = nil, share: CGFloat = 0.92, onDismissed: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.init(title: title, subtitle: subtitle, share: share, onDismissed: onDismissed, content: content, footer: { EmptyView() })
    }
}
