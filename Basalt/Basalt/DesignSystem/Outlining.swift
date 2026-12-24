import SwiftUI

// A screen that is loading is drawn by the same views that draw it once it has loaded, given stand-in
// content and told to show only their outline. So every mark is where the real thing will be, at every
// text size, and nothing has to be kept in step by hand.

private struct OutlinedKey: EnvironmentKey { static let defaultValue = false }
private struct SlateKey: EnvironmentKey { static let defaultValue = false }
private struct CatchingLightKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// True while a view stands in for one that is still loading: words are bars and controls are hollows.
    var isOutlined: Bool {
        get { self[OutlinedKey.self] }
        set { self[OutlinedKey.self] = newValue }
    }

    /// True inside a sheet, which is smooth slate and not sand.
    var isOnSlate: Bool {
        get { self[SlateKey.self] }
        set { self[SlateKey.self] = newValue }
    }

    /// True for the bright copy of an outline, which is only seen where the light passes.
    var isCatchingLight: Bool {
        get { self[CatchingLightKey.self] }
        set { self[CatchingLightKey.self] = newValue }
    }
}

/// What every mark is filled with: a shallow hollow pressed into the sand.
struct MarkStyle: ShapeStyle {
    var strength = 1.0

    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        let isDark = environment.palette.isDark, isLit = environment.isCatchingLight
        // Dark slate is too dark to press a hollow into, so there an outline is a little raised instead.
        if isDark, environment.isOnSlate, environment.isOutlined, !isLit {
            return Color.white.opacity(strength * 0.075).shadow(.inner(color: .clear, radius: 0))
        }
        let fill = isLit ? Color.black.opacity(strength * 0.34) : Color.black.opacity(strength * (isDark ? 0.24 : 0.09))
        return fill.shadow(.inner(color: .black.opacity(isLit ? 0 : strength * (isDark ? 0.55 : 0.22)), radius: 1.5, x: 1.2, y: 1))
    }
}

/// Bars where words will be. The words are laid out and never drawn, so the bars take the room the words
/// will take and wrap where they will wrap.
struct WordOutline: ViewModifier {
    @Environment(\.multilineTextAlignment) private var alignment
    /// The height of one line.
    @State private var line: CGFloat = 0

    func body(content: Content) -> some View {
        content.hidden()
            .background {
                Text("0").lineLimit(1).fixedSize().hidden().onGeometryChange(for: CGFloat.self, of: \.size.height) { line = $0 }
            }
            .overlay {
                GeometryReader { proxy in
                    let lines = line > 0 ? max(Int((proxy.size.height / line).rounded()), 1) : 1
                    let step = proxy.size.height / CGFloat(lines)
                    ForEach(0..<lines, id: \.self) { index in
                        // The last line of a paragraph stops short.
                        let width = proxy.size.width * (lines > 1 && index == lines - 1 ? 0.55 : 1)
                        Capsule().fill(MarkStyle())
                            .frame(width: width, height: step * 0.42)
                            .frame(width: proxy.size.width, height: step, alignment: alignment == .center ? .center : .leading)
                            .offset(y: step * CGFloat(index))
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

/// Four tall hollows and a gap, where the time will stand.
struct TimeOutline: ViewModifier {
    var size: CGFloat

    func body(content: Content) -> some View {
        content.hidden().overlay {
            HStack(spacing: size * 0.075) {
                ForEach(0..<4, id: \.self) { digit in
                    Capsule().fill(MarkStyle(strength: 0.62)).frame(width: size * 0.225).padding(.trailing, digit == 1 ? size * 0.13 : 0)
                }
            }
            .frame(height: size * 0.72)
        }
    }
}
