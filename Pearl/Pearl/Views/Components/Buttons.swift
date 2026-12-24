import SwiftUI

/// The three weights of button.
struct ActionStyle: ButtonStyle {
    enum Weight { case primary, secondary, plain }

    var weight = Weight.primary
    var fillsWidth = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // Past this size a short title no longer fits one line of a button that fills the phone.
            .typeStyle(.button, maximumScale: 1.8)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, weight == .plain ? 4 : 28)
            .padding(.vertical, 15)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: Space.target)
            .foregroundStyle(weight == .primary ? Palette.onInk : Palette.ink)
            .background { background }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .motion(.touch, value: configuration.isPressed)
    }

    @ViewBuilder
    private var background: some View {
        switch weight {
        case .primary: Capsule(style: .circular).fill(Palette.ink)
        case .secondary: Capsule(style: .circular).fill(Palette.lit)
        case .plain: EmptyView()
        }
    }
}

extension ButtonStyle where Self == ActionStyle {
    static var primaryAction: ActionStyle { ActionStyle() }
    static var secondaryAction: ActionStyle { ActionStyle(weight: .secondary) }
    static var plainAction: ActionStyle { ActionStyle(weight: .plain) }
}

/// Dims slightly under the finger. For rows and shapes that already look tappable.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .motion(.touch, value: configuration.isPressed)
    }
}

/// A lone icon with a full-size touch target and a spoken name.
struct IconButton: View {
    let icon: IconName
    let label: String
    let action: () -> Void

    init(_ icon: IconName, label: String, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Icon(icon)
                .frame(minWidth: Space.target, minHeight: Space.target)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }
}

#Preview("Buttons") {
    VStack(spacing: 20) {
        Button("Add $4.80") {}.buttonStyle(.primaryAction)
        Button("Try again") {}.buttonStyle(.secondaryAction)
        Button("Remove bill") {}.buttonStyle(.plainAction)
        Button("Save limit") {}.buttonStyle(.primaryAction).disabled(true)
        IconButton(.plan, label: "Month plan") {}
    }
    .padding(40)
    .foregroundStyle(Palette.ink)
    .background(Palette.ground)
}
