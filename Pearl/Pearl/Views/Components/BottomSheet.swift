import SwiftUI

/// The app's sheet. It is as tall as its content, can be pulled up when there is `more` to see,
/// follows the finger, and settles or leaves according to where a flick was heading.
struct BottomSheet<Content: View, More: View, Footer: View>: View {
    private enum Detent { case fitted, full }

    let title: String
    /// Whether there is anything in `more` worth pulling up for.
    var canExpand: Bool
    /// Shows a pencil beside the close button.
    var onEdit: (() -> Void)?
    let onClose: () -> Void
    @ViewBuilder let content: Content
    /// Shown below the content once the sheet is pulled to full height.
    @ViewBuilder let more: More
    /// Stays at the bottom, clear of the scrolling part.
    @ViewBuilder let footer: Footer

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var detent = Detent.fitted
    @State private var drag: CGFloat = 0
    @State private var isLeaving = false
    @GestureState private var isDragging = false
    @State private var headerHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0
    @State private var isShort = false

    var body: some View {
        GeometryReader { proxy in
            let full = proxy.size.height - 12
            let fitted = min(headerHeight + contentHeight + footerHeight, full)
            let resting = detent == .full && canExpand ? full : fitted
            // Dragging up grows the sheet, dragging down below its fitted height moves it away.
            let wanted = resting - drag
            let height = min(max(wanted, fitted), canExpand ? full : fitted)
            let overshoot = wanted - height

            VStack(spacing: 0) {
                header
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                    .gesture(dragGesture(resting: resting, fitted: fitted, full: full))
                ScrollView {
                    VStack(spacing: 0) {
                        content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                        more.opacity(height > fitted + 24 ? 1 : 0)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                .frame(height: max(height - headerHeight - footerHeight, 0))
                // Where there is more than fits, it fades out above the keys rather than being cut by them.
                .mask {
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, contentHeight > height - headerHeight - footerHeight + 1 ? .clear : .black], startPoint: .top, endPoint: .bottom)
                            .frame(height: 22)
                    }
                }
                footer
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
            }
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                // Reaches past the bottom so an upward tug never shows a gap.
                UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous)
                    .fill(Palette.sheet)
                    .overlay {
                        UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [Palette.edge.color(scheme), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.06)), lineWidth: 1)
                    }
                    .frame(height: height + 400)
            }
            .offset(y: overshoot < 0 ? -overshoot : -overshoot * 0.12)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .foregroundStyle(Palette.ink)
        .onGeometryChange(for: Bool.self) { $0.size.height < 700 } action: { isShort = $0 }
        .environment(\.isShortSheet, isShort)
        .onChange(of: isDragging) { _, dragging in
            // The system can cancel a drag without ending it. The sheet must not stay where it was left.
            guard !dragging, !isLeaving, drag != 0 else { return }
            withAnimation(Motion.surface.animation(reduced: reduceMotion)) { drag = 0 }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
    }

    private var header: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Palette.hairline)
                .frame(width: 36, height: 4)
                .padding(.top, 9)
                .accessibilityHidden(true)
            HStack {
                Text(title)
                    .typeStyle(.label, maximumScale: 1.7)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if canExpand {
                    IconButton(.down, label: detent == .full ? "Show less" : "Show more", action: toggleDetent)
                        .rotationEffect(.degrees(detent == .full ? 0 : 180))
                }
                if let onEdit { IconButton(.pencil, label: "Edit \(title)", action: onEdit) }
                IconButton(.close, label: "Close", action: onClose)
            }
            .padding(.leading, Space.edge)
            .padding(.trailing, Space.edge - 12)
        }
        .contentShape(Rectangle())
    }

    private func toggleDetent() {
        withAnimation(Motion.surface.animation(reduced: reduceMotion)) {
            detent = detent == .full ? .fitted : .full
        }
    }

    private func dragGesture(resting: CGFloat, fitted: CGFloat, full: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .updating($isDragging) { _, isDragging, _ in isDragging = true }
            .onChanged { drag = $0.translation.height }
            .onEnded { value in
                // Where the flick would come to rest, not where the finger let go.
                let landing = resting - value.predictedEndTranslation.height
                let shouldClose = landing < fitted * 0.55
                withAnimation(Motion.surface.animation(reduced: reduceMotion)) {
                    if !shouldClose {
                        detent = canExpand && abs(landing - full) < abs(landing - fitted) ? .full : .fitted
                        drag = 0
                    }
                }
                if shouldClose {
                    isLeaving = true
                    onClose()
                }
            }
    }
}

extension EnvironmentValues {
    /// Whether the sheet is on a phone too short for full-size keys and a figure together.
    @Entry var isShortSheet = false
}

private struct SheetGap: ViewModifier {
    let height: CGFloat
    @Environment(\.isShortSheet) private var isShort

    func body(content: Content) -> some View { content.padding(.top, isShort ? height * 0.4 : height) }
}

extension View {
    /// Space above part of a form, closed up on a short phone so the figure and the keys both fit.
    func sheetGap(_ height: CGFloat) -> some View { modifier(SheetGap(height: height)) }
}

extension BottomSheet where More == EmptyView {
    init(
        title: String, onClose: @escaping () -> Void,
        @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer
    ) {
        self.init(title: title, canExpand: false, onEdit: nil, onClose: onClose, content: content, more: { EmptyView() }, footer: footer)
    }
}

/// Dims the page behind a sheet. Tapping it closes the sheet.
struct SheetScrim: View {
    let onClose: () -> Void

    var body: some View {
        Rectangle()
            .fill(Palette.scrim)
            .ignoresSafeArea()
            .onTapGesture(perform: onClose)
            .accessibilityHidden(true)
    }
}

#Preview("Sheet") {
    ZStack {
        SheetScrim {}
        BottomSheet(title: "Groceries", canExpand: true, onClose: {}) {
            Text("Pull me up").typeStyle(.body).padding(40)
        } more: {
            Text("There was more").typeStyle(.body).padding(40)
        } footer: {
            Button("Save limit") {}.buttonStyle(ActionStyle(fillsWidth: true)).padding(Space.edge)
        }
    }
    .background(Palette.ground)
}
