import SwiftUI

/// The one main action on a screen, at full strength.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.self) private var environment

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.bodyStrong)
            .multilineTextAlignment(.center)
            .foregroundStyle(palette.onFill.color)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            // Never squeezed to its minimum when the words are large.
            .fixedSize(horizontal: false, vertical: true)
            .background(palette.fill.color, in: .rect(cornerRadius: 14))
            .opacity(isEnabled ? (configuration.isPressed ? 0.86 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(environment.motion(Motion.tap), value: configuration.isPressed)
    }
}

/// Dims slightly under the finger. For rows and icons that act as buttons. A finger that has swiped across
/// one has not pressed it. VoiceOver has no finger to follow, and always presses.
struct PressStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role) {
            TouchTrail.shared.tap { configuration.trigger() }
        } label: { configuration.label }
            .buttonStyle(Look())
    }

    private struct Look: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .contentShape(.rect)
                .opacity(configuration.isPressed ? 0.5 : 1)
        }
    }
}

/// An icon that does something, with room for a finger.
struct IconButton: View {
    var icon: Icon
    var label: String
    var size: CGFloat = 22
    var action: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            IconView(icon, size: size).foregroundStyle(palette.text.color).frame(minWidth: Metrics.target, minHeight: Metrics.target)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

/// A time as the sign over a gate shows it: black on yellow. Only what comes next has one.
struct SignPlate: View {
    var time: ClockText
    var style = TextStyle.figure

    @Environment(\.palette) private var palette

    var body: some View {
        ClockLabel(time: time, style: style)
            .foregroundStyle(palette.onSign.color)
            .padding(.horizontal, style == .figure ? 10 : 6)
            .padding(.vertical, style == .figure ? 5 : 2)
            .background(palette.sign.color, in: .rect(cornerRadius: style == .figure ? 5 : 3.5))
    }
}

/// A time with its am or pm set small beside it, on the same line.
struct ClockLabel: View {
    var time: ClockText
    var style: TextStyle

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(time.digits).textStyle(style)
            if !time.half.isEmpty { Text(time.half).textStyle(style == .display ? .title : .small) }
        }
        .fixedSize()
        .accessibilityElement()
        .accessibilityLabel(time.spoken)
    }
}

/// A short graduated scale, filled as far as the work is done. The same marks as on the instrument's rings.
struct TickScale: View {
    var share: Double
    var height: CGFloat = 12

    @Environment(\.palette) private var palette

    var body: some View {
        Ticks(height: height).fill(palette.outline.opacity(0.55).color)
            .overlay {
                GeometryReader { proxy in
                    Ticks(height: height).fill(palette.text.color)
                        .mask(alignment: .leading) { Rectangle().frame(width: proxy.size.width * share) }
                }
            }
            .frame(height: height)
            .accessibilityHidden(true)
    }

    private struct Ticks: Shape {
        var height: CGFloat

        func path(in rect: CGRect) -> Path {
            let count = max(Int((rect.width / 4.5).rounded()), 1)
            return Path { path in
                for index in 0...count {
                    let long = index % 5 == 0 ? height : height * 0.5
                    let x = (rect.width - 1.25) * CGFloat(index) / CGFloat(count)
                    path.addRect(CGRect(x: x, y: rect.maxY - long, width: 1.25, height: long))
                }
            }
        }
    }
}

/// The name of the trip, at the top of every screen. It opens the list of trips.
struct ScreenTitle<Trailing: View>: View {
    var title: String
    var detail: String?
    var onOpen: () -> Void
    @ViewBuilder var trailing: Trailing

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Button(action: onOpen) {
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 0) {
                            name(lines: 2)
                            dates
                        }
                    } else {
                        // The dates are the first to go when a name is long. The ruler below has them too.
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                name(lines: 1)
                                dates
                            }
                            .fixedSize()
                            name(lines: 1).fixedSize()
                            name(lines: 1)
                        }
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(minHeight: Metrics.target)
            }
            .buttonStyle(PressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([title, detail].compactMap { $0 }.joined(separator: ", "))
            .accessibilityHint("Opens your trips")
            .accessibilityAddTraits([.isHeader, .isButton])
            Spacer(minLength: 0)
            trailing
        }
        .padding(.leading, Metrics.margin)
        .padding(.trailing, Metrics.margin - 11)
    }

    private func name(lines: Int) -> some View {
        HStack(spacing: 6) {
            Text(title).textStyle(.title).foregroundStyle(palette.text.color).lineLimit(lines)
            IconView(.down, size: 17).foregroundStyle(palette.outline.color).padding(.top, 5)
        }
    }

    @ViewBuilder
    private var dates: some View {
        if let detail { Text(detail).textStyle(.caption).foregroundStyle(palette.textQuiet.color) }
    }
}
