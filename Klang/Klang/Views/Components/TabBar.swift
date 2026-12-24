import SwiftUI

/// Three words on a fine scale. The scale runs the width of the screen, and the one long mark on it slides to
/// stand over where you are.
struct TabBar: View {
    @Binding var selection: AppTab
    /// Off where the screen floats a button above the bar and fades its own content under that.
    var fadesContent = true
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let isSelected = tab == selection
                Button {
                    withAnimation(motion.settle) { selection = tab }
                } label: {
                    Text(tab.title).type(.tab).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle((isSelected ? palette.ink : palette.inkSoft).color)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(.top, 8)
        .overlay(alignment: .top) {
            TickRail(position: position).frame(height: 14)
        }
        .background { if fadesContent { Fade().padding(.top, -34) } else { palette.groundLow.color.ignoresSafeArea(edges: .bottom) } }
        // The labels are already large print; past this they would only collide.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
    }

    private var position: Double {
        let index = Double(AppTab.allCases.firstIndex(of: selection) ?? 0)
        return (index + 0.5) / Double(AppTab.allCases.count)
    }
}

/// The scale and its mark. Ticks near the mark stand a little taller, so it seems to push along a comb.
private struct TickRail: View, Animatable {
    var position: Double
    @Environment(\.palette) private var palette

    nonisolated var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let gap = 6.0, count = Int(size.width / gap), mark = position * size.width
            let start = (size.width - Double(count) * gap) / 2
            for index in 0...count {
                let x = start + Double(index) * gap
                let near = max(0, 1 - abs(x - mark) / 34)
                let lift = near * near * (3 - 2 * near)
                context.fill(Path(CGRect(x: x - 0.5, y: 0, width: 1, height: 3.5 + 4 * lift)),
                             with: .color(palette.ink.color.opacity(0.15 + 0.3 * lift)))
            }
            context.fill(Path(roundedRect: CGRect(x: mark - 1, y: 0, width: 2, height: 13), cornerRadius: 1),
                         with: .color(palette.ink.color))
        }
        .accessibilityHidden(true)
    }
}

/// Content dissolves into the ground under anything that floats at the bottom of the screen.
struct Fade: View {
    /// What it dissolves into, when that is not the ground.
    var surface: Paint?
    @Environment(\.palette) private var palette

    var body: some View {
        let color = (surface ?? palette.groundLow).color
        VStack(spacing: 0) {
            LinearGradient(stops: [
                .init(color: color.opacity(0), location: 0),
                .init(color: color.opacity(0.72), location: 0.5),
                .init(color: color.opacity(1), location: 1)
            ], startPoint: .top, endPoint: .bottom).frame(height: 40)
            color
        }
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview("Tab bar") {
    @Previewable @State var tab = AppTab.start
    VStack { Spacer(); TabBar(selection: $tab) }.background { Ground() }
}
