import SwiftUI

/// A named line to type on. The name stands beside what is typed, or over it when text is very large.
struct FieldRow: View {
    var title: String
    @Binding var text: String
    var prompt = ""
    var entry = Entry.sentence
    /// Lets it run to several lines.
    var isLong = false

    @FocusState private var isTyping: Bool
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        layout {
            Text(title).textStyle(.body).foregroundStyle(palette.textQuiet.color).accessibilityHidden(true)
                .frame(minWidth: typeSize.isAccessibilitySize ? nil : 92, alignment: .leading)
            TextField(title, text: $text, prompt: Text(prompt).foregroundStyle(palette.textQuiet.opacity(0.9).color), axis: isLong ? .vertical : .horizontal)
                .textFieldStyle(.plain)
                .textStyle(.body)
                .foregroundStyle(palette.text.color)
                .tint(palette.text.color)
                .entry(entry)
                .lineLimit(isLong ? 1...6 : 1...1)
                .focused($isTyping)
                .accessibilityLabel(title)
        }
        .padding(.vertical, 13)
        .frame(minHeight: 50)
        // The field is only as tall as its text. The whole row answers for it.
        .contentShape(Rectangle())
        .onTapGesture { isTyping = true }
        .hairline()
    }
}

/// A named line that opens something to choose from.
struct ChoiceRow: View {
    var title: String
    var value: String?
    var prompt = "Choose"
    var action: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
                layout {
                    Text(title).textStyle(.body).foregroundStyle(palette.textQuiet.color).frame(minWidth: typeSize.isAccessibilitySize ? nil : 92, alignment: .leading)
                    Text(value ?? prompt).textStyle(.body).foregroundStyle((value == nil ? palette.textQuiet : palette.text).color).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                IconView(.forward, size: 16).foregroundStyle(palette.outline.color)
            }
            .padding(.vertical, 13)
            .frame(minHeight: 50)
            .hairline()
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value ?? "Not chosen")
        .accessibilityAddTraits(.isButton)
    }
}

/// An icon, a title and a line about it, which open something.
struct LinkRow: View {
    var icon: Icon
    var title: String
    var detail: String
    var action: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                IconView(icon, size: 22).foregroundStyle(palette.outline.color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).textStyle(.body).foregroundStyle(palette.text.color)
                    Text(detail).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                IconView(.forward, size: 16).foregroundStyle(palette.outline.color)
            }
            .padding(.vertical, 11)
            .frame(minHeight: 56)
            .hairline(leading: 36)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A number with a step down and a step up.
struct StepRow: View {
    var title: String
    var value: String
    var onStep: (Int) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics

    var body: some View {
        HStack(spacing: 0) {
            Text(title).textStyle(.body).foregroundStyle(palette.textQuiet.color).frame(maxWidth: .infinity, alignment: .leading)
            IconButton(icon: .minus, label: "Less") { step(-1) }
            Text(value).textStyle(.bodyStrong).foregroundStyle(palette.text.color).frame(minWidth: 64)
            IconButton(icon: .plus, label: "More") { step(1) }.padding(.trailing, -10)
        }
        .frame(minHeight: 50)
        .hairline()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
    }

    private func step(_ way: Int) {
        haptics?.tick()
        onStep(way)
    }
}

/// A few choices in a line, on a scale with the index over the one chosen.
struct ScaleChoice<Choice: Hashable>: View {
    var label: String
    var choices: [Choice]
    var chosen: Choice
    var title: (Choice) -> String
    var icon: ((Choice) -> Icon)?
    var onChoose: (Choice) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var space

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) { ForEach(choices, id: \.self) { row($0) } }
            } else {
                HStack(spacing: 0) { ForEach(choices, id: \.self) { stop($0) } }
            }
        }
        .animation(environment.motion(Motion.settle), value: chosen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func stop(_ choice: Choice) -> some View {
        let isUp = choice == chosen
        return button(choice) {
            VStack(spacing: 6) {
                if let icon { IconView(icon(choice), size: 22) }
                Text(title(choice)).textStyle(icon == nil ? .body : .small).lineLimit(1).minimumScaleFactor(0.75)
                ZStack(alignment: .bottom) {
                    StopTicks().fill(palette.outline.opacity(0.7).color).frame(height: 6)
                    if isUp { Rectangle().fill(palette.text.color).frame(width: 2, height: 12).matchedGeometryEffect(id: "index", in: space) }
                }
                .frame(height: 12, alignment: .bottom)
            }
            .foregroundStyle((isUp ? palette.text : palette.textQuiet).color)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .bottom)
        }
    }

    private func row(_ choice: Choice) -> some View {
        button(choice) {
            HStack(spacing: 14) {
                RingMark(isDone: choice == chosen)
                Text(title(choice)).textStyle(.body).foregroundStyle(palette.text.color)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 50)
        }
    }

    private func button(_ choice: Choice, @ViewBuilder _ face: () -> some View) -> some View {
        Button {
            guard choice != chosen else { return }
            haptics?.click()
            onChoose(choice)
        } label: { face() }
            .buttonStyle(PressStyle())
            .accessibilityLabel(title(choice))
            .accessibilityAddTraits(choice == chosen ? [.isSelected] : [])
    }

    private struct StopTicks: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                let count = max(Int((rect.width / 7).rounded()) / 2 * 2, 2)
                for index in 0..<count {
                    let x = rect.width * (CGFloat(index) + 0) / CGFloat(count), long = index == count / 2 ? rect.height : rect.height * 0.55
                    path.addRect(CGRect(x: x - 0.5, y: rect.maxY - long, width: 1, height: long))
                }
            }
        }
    }
}

/// A plain text button, for what is not the main thing to do.
struct QuietButton: View {
    var title: String
    /// At the end of a row that has something else in it, instead of a row of its own.
    var isAside = false
    var action: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            Text(title).textStyle(.bodyStrong).foregroundStyle(palette.text.color)
                .frame(minWidth: 64, maxWidth: isAside ? nil : .infinity, minHeight: 50, alignment: isAside ? .trailing : .center)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

/// Deletes on the second tap. The first only asks, and forgets after a few seconds.
struct DeleteButton: View {
    var title: String
    var question: String
    var action: () -> Void

    @State private var isAsking = false
    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    var body: some View {
        Button {
            if isAsking { action() } else { isAsking = true }
        } label: {
            Text(isAsking ? question : title).textStyle(.body).foregroundStyle((isAsking ? palette.text : palette.textQuiet).color)
                .id(isAsking).transition(.blurFade)
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(PressStyle())
        .animation(environment.motion(Motion.settle), value: isAsking)
        .task(id: isAsking) {
            guard isAsking else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { isAsking = false }
        }
    }
}

extension View {
    /// The rule under a row.
    func hairline(leading: CGFloat = 0) -> some View { modifier(Hairline(leading: leading)) }
}

private struct Hairline: ViewModifier {
    var leading: CGFloat
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) { Rectangle().fill(palette.hairline.color).frame(height: 0.5).padding(.leading, leading) }
    }
}
