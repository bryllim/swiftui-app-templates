import SwiftUI

enum ShopTab: String, CaseIterable, Sendable {
    case shop, search, saved, orders, bag

    var title: String { rawValue.capitalized }
}

/// The navigation: five words over the foot of the page, which fades out beneath them.
struct WordBar: View {
    @Binding var selection: ShopTab
    let bagCount: Int?
    var isCounting = false
    /// Off where a page keeps a button of its own just above the words.
    var fades = true
    @Namespace private var line
    @Environment(\.motion) private var motion

    static let height = 58.0

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ShopTab.allCases, id: \.self) { tab in
                word(tab)
                if tab != ShopTab.allCases.last { Spacer(minLength: 0) }
            }
        }
        .padding(.horizontal, 20)
        .frame(height: Self.height)
        // As in the system's own bars: it stops growing, and holding a word shows it large instead.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background { PageFade(depth: fades ? PageFade.usual : 0).padding(.top, fades ? -PageFade.usual : 0).ignoresSafeArea(edges: .bottom) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func word(_ tab: ShopTab) -> some View {
        let isChosen = tab == selection
        return Button {
            Haptics.tick()
            withAnimation(motion(Motion.nudge)) { selection = tab }
        } label: {
            ZStack {
                if tab == .bag { BagLabel(count: bagCount, isCounting: isCounting) } else { Text(tab.title).type(.button) }
            }
            .lineLimit(1)
            .foregroundStyle(isChosen ? Tone.type : .typeSoft)
            .overlay(alignment: .bottom) {
                if isChosen { Rectangle().fill(.type).frame(height: 1.5).matchedGeometryEffect(id: "line", in: line).offset(y: 5) }
            }
            // The outer words keep to the margins, whatever room their targets need.
            .frame(minWidth: 44, minHeight: 48, alignment: tab == ShopTab.allCases.first ? .leading : tab == ShopTab.allCases.last ? .trailing : .center)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer { Text(tab.title) }
        .accessibilityLabel(tab == .bag ? BagWord.spoken(bagCount) : tab.title)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// Covers whatever scrolls beneath the words at one end of a page. Solid behind the words themselves,
/// with the fade only beyond them, so nothing ever shows through between two letters.
struct PageFade: View {
    /// The side of the screen it is solid at.
    var edge = VerticalEdge.bottom
    var depth = Self.usual

    /// How far the fade reaches past the words. Whoever places one makes room for it with a negative padding of this much.
    static let usual = 32.0

    var body: some View {
        VStack(spacing: 0) {
            if edge == .bottom { ramp }
            Rectangle().fill(.ground)
            if edge == .top { ramp }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var ramp: some View {
        Rectangle().fill(.ground)
            .mask {
                // Eased at both ends. A straight ramp shows as a line where it stops.
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.14), location: 0.25), .init(color: .black.opacity(0.5), location: 0.5),
                                       .init(color: .black.opacity(0.86), location: 0.75), .init(color: .black, location: 1)],
                               startPoint: edge == .bottom ? .top : .bottom, endPoint: edge == .bottom ? .bottom : .top)
            }
            .frame(height: depth)
    }
}

/// "Bag 2". Only "Bag" when it is empty or not known, never a nought.
private struct BagLabel: View {
    let count: Int?
    let isCounting: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text("Bag")
            if let count, count > 0 {
                Text(count, format: .number).monospacedDigit().contentTransition(.numericText(value: Double(count))).transition(.opacity)
            } else if isCounting {
                // Room for the figure that is probably coming, so the word need not step aside for it.
                Text(0, format: .number).monospacedDigit().hidden()
            }
        }
        .type(.button)
    }
}

/// The bag in a page's header, where a product lands.
struct BagWord: View {
    let count: Int?
    let isCounting: Bool
    let box: FrameBox
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            BagLabel(count: count, isCounting: isCounting)
                // The place of the last figure, whether or not there is one yet to land on.
                .overlay(alignment: .trailing) { Color.clear.frame(width: 9).tracksFrame(box) }
                .foregroundStyle(.type)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(.rect)
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityLabel(Self.spoken(count))
    }

    static func spoken(_ count: Int?) -> String {
        guard let count else { return "Bag" }
        return count == 0 ? "Bag, empty" : "Bag, \(count) \(count == 1 ? "item" : "items")"
    }
}

#Preview("Word bar") {
    @Previewable @State var tab = ShopTab.shop
    VStack {
        Spacer()
        WordBar(selection: $tab, bagCount: 3)
    }
    .background(.ground)
}
