import SwiftUI

/// A scrolling page. Light can stand above its top edge; it scrolls away with the content, and
/// stretches rather than parting from the edge when the page is pulled down.
struct Page<Content: View>: View {
    /// Strength of the light at the top, or nil for a plain page.
    var horizon: Double?
    @ViewBuilder let content: Content

    @State private var scrolled: CGFloat = 0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let inset = proxy.safeAreaInsets.top
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 56)
                    .background(alignment: .top) {
                        if let horizon {
                            Horizon(strength: horizon)
                                .motion(.light, value: horizon)
                                .visualEffect { view, frame in
                                    let pull = max(frame.frame(in: .scrollView).minY, 0)
                                    return view.scaleEffect(y: 1 + pull / Horizon.height, anchor: .top).offset(y: -pull - inset)
                                }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .scrollView).minY } action: { scrolled = $0 }
            }
            .scrollDismissesKeyboard(.immediately)
            .overlay(alignment: .top) { statusCover(inset) }
        }
        .foregroundStyle(Palette.ink)
        .background { Rectangle().fill(Palette.ground).ignoresSafeArea() }
    }

    /// Fades in once content is under the clock, so the two are never read together.
    private func statusCover(_ inset: CGFloat) -> some View {
        let ground = Palette.ground.color(scheme)
        return LinearGradient(
            stops: [.init(color: ground, location: 0), .init(color: ground.opacity(0.9), location: 0.6), .init(color: ground.opacity(0), location: 1)],
            startPoint: .top, endPoint: .bottom
        )
        .frame(height: inset + 22)
        .offset(y: -inset)
        .opacity(min(max(scrolled / 40, 0), 1))
        .allowsHitTesting(false)
    }
}

/// Holds an empty or failed message in the space the page has.
struct MessagePage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { Rectangle().fill(Palette.ground).ignoresSafeArea() }
    }
}

/// A heading with room above it.
struct SectionHeading: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .typeStyle(.heading)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail).typeStyle(.body).foregroundStyle(Palette.inkSoft)
            }
        }
        .padding(.top, Space.section)
        .padding(.bottom, 8)
    }
}

/// A hairline between rows, starting where the text does.
struct RowRule: View {
    var inset: CGFloat = 40

    var body: some View {
        Rectangle().fill(Palette.hairline).frame(height: 1).padding(.leading, inset)
    }
}

#Preview("Page") {
    Page(horizon: 1) {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeading(title: "Bills this month", detail: "Two to come")
            Text("Rent").typeStyle(.label).padding(.vertical, Space.row)
            RowRule()
            Text("Phone").typeStyle(.label).padding(.vertical, Space.row)
        }
        .padding(.horizontal, Space.edge)
    }
}
