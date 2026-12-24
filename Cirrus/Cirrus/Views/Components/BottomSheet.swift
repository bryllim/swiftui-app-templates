import SwiftUI

enum SheetDetent: Hashable, Sendable {
    /// As tall as the content, up to the available height.
    case fitted
    /// As tall as the content, up to this share of the available height.
    case upTo(CGFloat)
}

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

/// The app's own bottom sheet: detents, flick-to-dismiss, a scrim, and a pinned footer.
///
/// It sits inside the safe area, so the keyboard shortens it from below and the
/// footer stays in reach. Dragging is limited to the header, which leaves the
/// content free to scroll or to have drags of its own.
///
/// At accessibility text sizes only the title stays put. A pinned footer would take most of the sheet, so it scrolls
/// with the content instead.
///
/// Unlike the sky, a sheet follows the light or dark appearance of the phone, and hands its ink on to what is in it.
struct BottomSheet<Content: View, Footer: View>: View {
    var title: String
    var detents: [SheetDetent] = [.fitted]
    /// Called once the sheet has finished leaving.
    var onDismissed: () -> Void
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    @Environment(\.colorScheme) private var scheme
    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isShown = false
    @State private var detentIndex = 0
    @State private var drag: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @State private var headerHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0

    private var isRoomy: Bool { !typeSize.isAccessibilitySize }
    private var ink: Ink { .onSheet(scheme) }

    var body: some View {
        GeometryReader { proxy in
            let available = proxy.size.height - 12
            let height = panelHeight(available: available)
            ZStack(alignment: .bottom) {
                Color.black.opacity(Ink.scrim(scheme))
                    .ignoresSafeArea()
                    .opacity(isShown ? 1 - Double(max(drag, 0) / max(height, 1)) * 0.7 : 0)
                    .onTapGesture(perform: dismiss)
                    .accessibilityHidden(true)
                panel(available: available)
                    .frame(height: height)
                    .background(alignment: .top) { surface }
                    // Far enough to clear the home indicator area as well.
                    .offset(y: isShown ? max(drag, 0) : height + 120)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
        }
        .environment(\.dismissSheet, dismiss)
        .environment(\.ink, ink)
        .foregroundStyle(ink.color)
        // The scrim is dark enough for a white clock over any sky.
        .preference(key: StatusInk.self, value: isShown ? true : nil)
        .onAppear { withAnimation(environment.motion(Motion.settle)) { isShown = true } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, dismiss)
    }

    private func panel(available: CGFloat) -> some View {
        VStack(spacing: 0) {
            header
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
                .contentShape(.rect)
                .gesture(dragGesture(available: available))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content
                        .padding(.bottom, 24)
                    if !isRoomy { footer }
                }
                .padding(.horizontal, Metrics.margin)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                    // The first height is simply how tall the sheet is. After that it grows or shrinks to fit.
                    withAnimation(contentHeight == 0 ? nil : environment.motion(Motion.settle)) { contentHeight = height }
                }
            }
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
            Capsule().fill(ink.color.opacity(0.28)).frame(width: 36, height: 4)
                .accessibilityHidden(true)
            HStack(alignment: .top) {
                Text(title).typeStyle(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).padding(.top, 4)
                Spacer()
                IconButton(icon: .close, label: "Close", action: dismiss)
                    .offset(x: 10)
            }
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private var surface: some View {
        UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34)
            .fill(Ink.paper(scheme))
            .overlay {
                // Light catching the top edge is what lifts the sheet, not a shadow.
                UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(scheme == .dark ? 0.14 : 0.9), .clear],
                                                 startPoint: .top, endPoint: .init(x: 0.5, y: 0.2)), lineWidth: 1)
            }
            .overlay(alignment: .top) {
                // Upward drags stretch the panel a little; this keeps its foot covered.
                Rectangle().fill(Ink.paper(scheme)).padding(.top, 60).padding(.bottom, -400).padding(.horizontal, 1)
            }
            .ignoresSafeArea(.container, edges: .bottom)
    }

    // MARK: Heights

    private func height(of detent: SheetDetent, available: CGFloat) -> CGFloat {
        let fitted = min(contentHeight + headerHeight + (isRoomy ? footerHeight : 0), available)
        return switch detent {
        case .fitted: fitted
        case .upTo(let share): min(fitted, available * share)
        }
    }

    private func panelHeight(available: CGFloat) -> CGFloat {
        let resting = height(of: detents[min(detentIndex, detents.count - 1)], available: available)
        // Pulling up past the top gives, but less and less.
        let stretch = drag < 0 ? pow(-drag, 0.75) : 0
        return min(max(resting + stretch, 0), available)
    }

    private func dragGesture(available: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { drag = $0.translation.height }
            .onEnded { value in
                let resting = height(of: detents[detentIndex], available: available)
                // Where the sheet would drift to if let go: this is what makes a flick count.
                let projected = resting - value.predictedEndTranslation.height
                let heights = detents.map { height(of: $0, available: available) }
                if projected < (heights.min() ?? 0) * 0.55 {
                    dismiss()
                    return
                }
                let nearest = heights.indices.min { abs(heights[$0] - projected) < abs(heights[$1] - projected) }
                withAnimation(environment.motion(Motion.settle)) {
                    detentIndex = nearest ?? 0
                    drag = 0
                }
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

extension BottomSheet where Footer == EmptyView {
    init(title: String, detents: [SheetDetent] = [.fitted], onDismissed: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.init(title: title, detents: detents, onDismissed: onDismissed, content: content, footer: { EmptyView() })
    }
}

#Preview("Sheet") {
    ZStack {
        Ink.deep.ignoresSafeArea()
        BottomSheet(title: "Units", onDismissed: {}) { Text("Celsius").typeStyle(.body).frame(maxWidth: .infinity, alignment: .leading) }
    }
}
