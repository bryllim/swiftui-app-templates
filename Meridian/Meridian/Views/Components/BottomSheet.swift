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

/// How much of the window's foot the buttons of the front sheet take, for whatever has to stay clear of them.
struct SheetFoot: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = nextValue() ?? value }
}

/// The app's own bottom sheet: as tall as what is in it, thrown away with a flick, with a footer that stays in reach.
///
/// It sits inside the safe area, so the keyboard shortens it from below. Dragging is limited to the header,
/// which leaves the content free to scroll and to have rulers of its own. At accessibility text sizes the
/// footer scrolls with the content, because pinned it would take most of the sheet.
struct BottomSheet<Content: View, Footer: View>: View {
    var title: String
    /// Fills the height there is, for lists that change as they are searched.
    var isTall = false
    /// Goes back a step inside the sheet. While there is one, it takes the place of the way out.
    var onBack: (() -> Void)?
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
    private static var corner: CGFloat { 26 }

    var body: some View {
        GeometryReader { proxy in
            let available = proxy.size.height - Metrics.small, height = height(in: available)
            ZStack(alignment: .bottom) {
                palette.scrim.color
                    .ignoresSafeArea()
                    .opacity(isShown ? 1 - Double(max(drag, 0) / max(height, 1)) * 0.7 : 0)
                    .onTapGesture(perform: dismiss)
                    .accessibilityHidden(true)
                panel(height: height)
                    .frame(height: height)
                    .background(alignment: .top) { surface }
                    // Far enough to clear the home indicator area as well.
                    .offset(y: isShown ? max(drag, 0) : height + 120)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
        }
        .environment(\.dismissSheet, dismiss)
        .preference(key: SheetFoot.self, value: isRoomy ? footerHeight : 0)
        .onAppear { withAnimation(environment.motion(Motion.settle)) { isShown = true } }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { if let onBack { onBack() } else { dismiss() } }
    }

    private func panel(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            header
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
                .contentShape(.rect)
                .gesture(dragGesture(height: height))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content.padding(.bottom, Metrics.large)
                    if !isRoomy { footer }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Metrics.margin)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { next in
                    // The first height is simply how tall the sheet is. After that it grows or shrinks to fit.
                    withAnimation(contentHeight == 0 ? nil : environment.motion(Motion.settle)) { contentHeight = next }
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
        VStack(spacing: 10) {
            Capsule().fill(palette.outline.color).frame(width: 34, height: 3.5)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if let onBack {
                    IconButton(icon: .back, label: "Back", action: onBack).padding(.leading, -14).padding(.trailing, 2)
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 9 }
                }
                Text(title).textStyle(.title).foregroundStyle(palette.text.color)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHidden(title.trimmed.isEmpty)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if onBack == nil {
                    IconButton(icon: .close, label: "Close", action: dismiss).padding(.trailing, -10)
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 9 }
                }
            }
            .frame(minHeight: Metrics.target)
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 9)
        .padding(.bottom, Metrics.hair)
    }

    private var surface: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: Self.corner, topTrailingRadius: Self.corner)
        return shape.fill(palette.raised.color)
            .overlay {
                // Light catching the top edge is what lifts the sheet, not a shadow.
                shape.strokeBorder(LinearGradient(colors: [palette.metalEdge.opacity(palette.isDark ? 0.2 : 1).color, palette.metalEdge.opacity(0).color],
                                                  startPoint: .top, endPoint: .init(x: 0.5, y: 0.12)), lineWidth: 1)
            }
            .overlay(alignment: .top) {
                // Upward drags stretch the panel a little; this keeps its foot covered.
                Rectangle().fill(palette.raised.color).padding(.top, 80).padding(.bottom, -400)
            }
            .ignoresSafeArea(.container, edges: .bottom)
    }

    private func height(in available: CGFloat) -> CGFloat {
        let fitted = contentHeight + headerHeight + (isRoomy ? footerHeight : 0), resting = isTall ? available : min(fitted, available)
        // Pulling up past the top gives, but less and less.
        return min(max(resting + (drag < 0 ? pow(-drag, 0.75) : 0), 0), available)
    }

    private func dragGesture(height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { drag = $0.translation.height }
            .onEnded { value in
                // Where the sheet would drift to if let go: this is what makes a flick count.
                if value.predictedEndTranslation.height > height * 0.45 {
                    dismiss()
                } else {
                    withAnimation(environment.motion(Motion.settle)) { drag = 0 }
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
    init(title: String, isTall: Bool = false, onBack: (() -> Void)? = nil, onDismissed: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.init(title: title, isTall: isTall, onBack: onBack, onDismissed: onDismissed, content: content, footer: { EmptyView() })
    }
}

/// What a sheet shows in each of its states. Its bones sit where its content will.
struct SheetStage<Model: ScreenModel, Bones: View, Page: View>: View {
    let model: Model
    var emptyTitle = ""
    var emptyMessage = ""
    /// About how tall the page will be, so that the sheet opens at its height and does not grow into it.
    var height: CGFloat = 0
    @ViewBuilder var bones: Bones
    @ViewBuilder var page: (Model.Content) -> Page

    var body: some View {
        switch model.state {
        case .empty: SheetMessage(mood: .idle, title: emptyTitle, message: emptyMessage)
        case .failed(let failure):
            SheetMessage(mood: .lost, title: failure.title, message: failure.message, actionTitle: "Try again") { Task { await model.retry() } }
        case .loading, .loaded:
            LoadingStage(isLoading: model.state.isLoading) { bones.frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading) } content: {
                if let content = model.state.value { page(content) }
            }
        }
    }
}

/// The instrument and a sentence, at the size of a sheet or a section.
struct SheetMessage: View {
    var mood: Mood
    var title: String
    var message: String
    var actionTitle: String?
    var action: () -> Void = {}

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            GyroView(state: GyroState(mood: mood), diameter: 168, hasEntrance: true, label: mood.spoken).padding(.vertical, Metrics.large)
            VStack(spacing: 6) {
                Text(title).textStyle(.heading).foregroundStyle(palette.text.color).accessibilityAddTraits(.isHeader)
                Text(message).textStyle(.body).foregroundStyle(palette.textQuiet.color).frame(maxWidth: 300)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            if let actionTitle { Button(actionTitle, action: action).buttonStyle(PrimaryButtonStyle()).padding(.top, Metrics.large) }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, Metrics.small)
    }
}
