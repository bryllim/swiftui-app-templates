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

/// The app's own sheet: a slab with its upper corners cut, as tall as what is on it, and sent away with a flick.
///
/// It sits inside the safe area, so the keyboard shortens it from below and the footer stays in reach. Only the
/// header can be dragged, which leaves the content free to scroll. At accessibility text sizes the footer would take
/// most of the sheet if it stayed put, so there it scrolls with the rest.
struct BottomSheet<Content: View, Footer: View>: View {
    var title: String
    /// Called once the sheet has finished leaving.
    var onDismissed: () -> Void
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isShown = false
    @State private var drag: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @State private var headerHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0

    private var isRoomy: Bool { !typeSize.isAccessibilitySize }

    var body: some View {
        GeometryReader { proxy in
            let available = proxy.size.height - Metrics.small
            let resting = min(contentHeight + headerHeight + (isRoomy ? footerHeight : 0), available)
            // Pulling up past the top gives, but less and less.
            let height = min(resting + (drag < 0 ? pow(-drag, 0.75) : 0), available)
            ZStack(alignment: .bottom) {
                palette.scrim.color
                    .ignoresSafeArea()
                    .opacity(isShown ? 1 - Double(max(drag, 0) / max(height, 1)) * 0.7 : 0)
                    .onTapGesture(perform: dismiss)
                    .accessibilityHidden(true)
                panel(resting: resting)
                    .frame(height: height)
                    .background(alignment: .top) { surface }
                    // Far enough to clear the home indicator as well.
                    .offset(y: isShown ? max(drag, 0) : height + 120)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
        }
        .environment(\.palette, palette.onSheet)
        .environment(\.dismissSheet, dismiss)
        .onAppear { withAnimation(environment.motion(Motion.settle)) { isShown = true } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, dismiss)
    }

    private func panel(resting: CGFloat) -> some View {
        VStack(spacing: 0) {
            header
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
                .contentShape(.rect)
                .gesture(dragging(resting: resting))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content.padding(.bottom, Metrics.large)
                    if !isRoomy { footer }
                }
                .padding(.horizontal, Metrics.margin)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                    // The first height is simply how tall the sheet is. After that it grows or shrinks to fit.
                    withAnimation(contentHeight == 0 ? nil : environment.motion(Motion.settle)) { contentHeight = height }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .mask {
                // Content slips out of sight above the footer instead of being cut by it.
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 20)
                }
            }
            if isRoomy {
                footer
                    .padding(.horizontal, Metrics.margin)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { footerHeight = $0 }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            CutRectangle(corner: 1).fill(palette.outline.color).frame(width: 34, height: 3)
                .accessibilityHidden(true)
            HStack(alignment: .top) {
                Text(title).textStyle(.title).foregroundStyle(palette.text.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 5)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                IconButton(icon: .close, label: "Close", action: dismiss).offset(x: 10)
            }
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 11)
        .padding(.bottom, Metrics.small)
    }

    private var surface: some View {
        CutTop(corner: 24)
            .fill(palette.raised.color)
            .overlay {
                // Light along the upper edge lifts it off the page. A shadow would not show on black.
                CutTop(corner: 24, isOpen: true).stroke(
                    LinearGradient(colors: [palette.edge.opacity(palette.isDark ? 0.34 : 1).color, palette.edge.opacity(palette.isDark ? 0.06 : 0.4).color],
                                   startPoint: .topLeading, endPoint: .topTrailing), lineWidth: 1)
            }
            // Pulled upwards the panel stretches, and this keeps its foot covered.
            .overlay(alignment: .top) { palette.raised.color.padding(.top, 60).padding(.bottom, -400) }
            .ignoresSafeArea(.container, edges: .bottom)
    }

    private func dragging(resting: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { drag = $0.translation.height }
            .onEnded { value in
                // Where it would drift to if let go, which is what makes a flick count.
                if value.predictedEndTranslation.height > resting * 0.45 { return dismiss() }
                withAnimation(environment.motion(Motion.settle)) { drag = 0 }
            }
    }

    private func dismiss() {
        withAnimation(environment.motion(Motion.settle), completionCriteria: .logicallyComplete) {
            isShown = false
        } completion: {
            onDismissed()
        }
    }
}

/// A slab with its two upper corners cut off.
private struct CutTop: Shape {
    var corner: CGFloat
    /// Only the upper edge.
    var isOpen = false

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: isOpen ? rect.minY + corner : rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + corner))
            path.addLine(to: CGPoint(x: rect.minX + corner, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - corner, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + corner))
            guard !isOpen else { return }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
