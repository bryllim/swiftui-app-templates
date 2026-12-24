import SwiftUI

extension AppTab {
    var icon: IconName {
        switch self {
        case .home: .home
        case .budgets: .budgets
        case .activity: .activity
        }
    }
}

/// Three places in a floating capsule, and the add button beside it. The page fades out underneath.
struct FloatingBar: View {
    @Binding var selection: AppTab
    let onAdd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace

    static let height: CGFloat = 60

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases) { tab($0) }
            }
            .padding(.horizontal, 6)
            .frame(height: Self.height)
            .raised(in: Capsule(style: .circular))
            addButton
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .background { GroundFade().padding(.top, -44).ignoresSafeArea(edges: .bottom) }
        .sensoryFeedback(Haptic.tick, trigger: selection)
        .accessibilityElement(children: .contain)
    }

    private func tab(_ tab: AppTab) -> some View {
        let isSelected = tab == selection
        return Button {
            withAnimation(Motion.touch.animation(reduced: reduceMotion)) { selection = tab }
        } label: {
            Icon(tab.icon, maximumScale: 1.1)
                .foregroundStyle(isSelected ? Palette.ink : Palette.inkSoft)
                .frame(width: 64, height: 48)
                .background {
                    if isSelected {
                        Capsule(style: .circular).fill(Palette.lit).matchedGeometryEffect(id: "selection", in: namespace)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Text(tab.title) }
    }

    private var addButton: some View {
        Button(action: onAdd) {
            Icon(.plus, maximumScale: 1.1)
                .foregroundStyle(Palette.onInk)
                .frame(width: Self.height, height: Self.height)
                .background(Circle().fill(Palette.ink))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Add an entry")
        .accessibilityShowsLargeContentViewer { Text("Add an entry") }
    }
}

/// The ground rising over the page, so rows leave quietly instead of being cut by the bar.
struct GroundFade: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ground = Palette.ground.color(scheme)
        LinearGradient(
            stops: [
                .init(color: ground.opacity(0), location: 0), .init(color: ground.opacity(0.55), location: 0.25),
                .init(color: ground.opacity(0.9), location: 0.5), .init(color: ground, location: 0.75)
            ],
            startPoint: .top, endPoint: .bottom
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct Raised<Outline: InsettableShape>: ViewModifier {
    let outline: Outline
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.background {
            outline.fill(Palette.raised)
                .overlay {
                    // Light from above catches the top edge and is gone by halfway down.
                    outline.strokeBorder(
                        LinearGradient(colors: [Palette.edge.color(scheme), .clear], startPoint: .top, endPoint: .center),
                        lineWidth: 1
                    )
                }
                .shadow(color: .black.opacity(scheme == .dark ? 0.6 : 0.08), radius: 18, y: 8)
        }
    }
}

extension View {
    /// A surface one step off the ground, for the few things that float over the page.
    func raised(in outline: some InsettableShape) -> some View { modifier(Raised(outline: outline)) }
}

/// The message that rises above the bar.
struct NoticeBar: View {
    let notice: NoticeViewModel.Notice
    let onUndo: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            message
            Spacer(minLength: 8)
            if notice.canUndo {
                Button(action: onUndo) {
                    Text("Undo").typeStyle(.button, maximumScale: 1.6).fixedSize().frame(minWidth: Space.target, minHeight: Space.target).contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 22)
        .padding(.vertical, notice.canUndo ? 5 : 15)
        .raised(in: RoundedRectangle(cornerRadius: 27, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    /// Only the name gives way when there is not enough room; what happened to it always shows.
    @ViewBuilder
    private var message: some View {
        if let subject = notice.subject {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(spacing: 5))
            layout {
                Text(verbatim: subject).lineLimit(1).truncationMode(.tail)
                Text(notice.text).lineLimit(1).fixedSize()
            }
            .typeStyle(.label, maximumScale: 1.6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(notice.sentence)
        } else {
            Text(notice.text).typeStyle(.label, maximumScale: 1.6).lineLimit(3)
        }
    }
}

#Preview("Floating bar") {
    @Previewable @State var tab = AppTab.home
    VStack(spacing: 24) {
        Spacer()
        NoticeBar(notice: .init(text: "deleted", subject: "New washing machine, second payment", removed: SeedLedger.make(today: Day(2026, 5, 9)).transactions.first)) {}
            .padding()
        FloatingBar(selection: $tab) {}
    }
    .background(Palette.ground)
}
