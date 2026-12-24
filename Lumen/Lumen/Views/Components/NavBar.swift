import SwiftUI

/// Three small marks at the bottom edge, the current one lit. Touching them brings up
/// their names, and a finger can slide between them before letting go.
struct NavBar: View {
    @Binding var selection: AppTab

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    @GestureState private var finger: CGPoint?
    @State private var hovered: AppTab?
    @State private var showsNames = false

    private var isOpen: Bool { showsNames || typeSize.isAccessibilitySize }
    private var spacing: CGFloat { isOpen ? 100 : 68 }
    private var lit: AppTab { hovered ?? selection }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                mark(tab)
            }
        }
        .frame(height: Metrics.navHeight)
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0).updating($finger) { value, finger, _ in finger = value.location })
        .onChange(of: finger) { old, new in
            if let new { follow(new) } else if old != nil { release() }
        }
        .frame(maxWidth: .infinity)
        .animation(environment.motion(Motion.settle), value: isOpen)
        .animation(environment.motion(Motion.tap), value: lit)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func mark(_ tab: AppTab) -> some View {
        let isLit = tab == lit
        return VStack(spacing: 5) {
            IconView(tab.icon, size: 22)
                .foregroundStyle(isLit ? palette.text.color : palette.outline.color)
                .background { glow.opacity(isLit ? 1 : 0) }
            if isOpen {
                Text(tab.title)
                    .textStyle(.small)
                    .foregroundStyle(isLit ? palette.text.color : palette.textQuiet.color)
                    .fixedSize()
                    .transition(.opacity.combined(with: .offset(y: 6)))
            }
        }
        // Sized before it becomes an element, so what VoiceOver outlines is the whole
        // target and not just the glyph.
        .frame(width: spacing, height: Metrics.navHeight)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(tab == selection ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { select(tab) }
    }

    /// The current mark throws a little light of its own.
    private var glow: some View {
        RadialGradient(colors: [palette.rim.opacity(palette.isDark ? 0.13 : 0.8).color, palette.rim.opacity(0).color],
                       center: .center, startRadius: 0, endRadius: 26)
            .frame(width: 60, height: 60)
            .allowsHitTesting(false)
    }

    private func follow(_ point: CGPoint) {
        showsNames = true
        let index = Int((point.x / spacing).rounded(.down))
        let tab = AppTab.allCases[min(max(index, 0), AppTab.allCases.count - 1)]
        guard tab != hovered else { return }
        if hovered != nil { haptics?.tick() }
        hovered = tab
    }

    private func release() {
        if let hovered { select(hovered) }
        hovered = nil
        Task {
            // Long enough to read the name of the place just chosen.
            try? await Task.sleep(for: .seconds(0.9))
            if finger == nil { showsNames = false }
        }
    }

    private func select(_ tab: AppTab) {
        guard tab != selection else { return }
        haptics?.tick()
        withAnimation(environment.motion(Motion.settle)) { selection = tab }
    }
}

#Preview("Navigation") {
    @Previewable @State var tab = AppTab.home
    NavBar(selection: $tab).padding(40).background(Palette.dark.ground.color)
}
