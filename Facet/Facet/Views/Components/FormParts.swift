import SwiftUI

/// Something to do that is not the one main thing: words alone, with a full-size target.
struct TextButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.bodyStrong)
            .foregroundStyle(palette.text.color)
            .frame(minHeight: 48)
            .contentShape(.rect)
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
            .animation(Motion.tap, value: configuration.isPressed)
    }
}

/// A line to write on, with its name above it.
struct LineField: View {
    var name: String
    @Binding var text: String
    var hint = ""
    /// Set in the face used for words being learned.
    var isWord = false
    var lines = 1

    @Environment(\.palette) private var palette
    @FocusState private var isFocused: Bool
    @ScaledMetric(relativeTo: .title) private var wordSize: CGFloat = 25

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).textStyle(.caption).foregroundStyle(palette.textQuiet.color).accessibilityHidden(true)
            field
                .textFieldStyle(.plain)
                .foregroundStyle(palette.text.color)
                .tint(palette.text.color)
                .focused($isFocused)
                .frame(minHeight: 34)
                .padding(.bottom, 7)
                .accessibilityLabel(name)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill((isFocused ? palette.text : palette.outline).color).frame(height: 1)
        }
        .animation(Motion.tap, value: isFocused)
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
    }

    @ViewBuilder
    private var field: some View {
        let prompt = Text(hint).foregroundStyle(palette.textQuiet.color)
        if isWord {
            TextField(name, text: $text, prompt: prompt, axis: .vertical).lineLimit(1...3)
                .font(Font(Typeface.gloock.font(size: min(wordSize, 48))))
                // Serifs hang outside the letters they belong to, and a field trims them at its own edge.
                .padding(.leading, 2)
        } else {
            TextField(name, text: $text, prompt: prompt, axis: .vertical).lineLimit(lines...max(lines, 6)).textStyle(.body)
        }
    }
}

/// A few words of which one holds. The one that does is at full strength, with a mark under it.
struct WordChoice<Value: Hashable>: View {
    struct Option: Identifiable {
        var id: Value
        var title: String
        /// A quiet number after the word.
        var count: Int?
    }

    var name: String
    var options: [Option]
    @Binding var selection: Value

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @Namespace private var marks

    private static var gap: CGFloat { 22 }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(options) { option in button(option).id(option.id) }
                }
                .padding(.horizontal, Metrics.margin - Self.gap / 2)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onChange(of: selection, initial: true) { _, chosen in
                withAnimation(environment.motion(Motion.settle)) { reader.scrollTo(chosen) }
            }
        }
        // Runs to the edges of the screen, so that words leave it and are not cut short.
        .padding(.horizontal, -Metrics.margin)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }

    private func button(_ option: Option) -> some View {
        let isChosen = option.id == selection
        return Button {
            guard !isChosen else { return }
            haptics?.tick()
            withAnimation(environment.motion(Motion.settle)) { selection = option.id }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(option.title).textStyle(.body)
                if let count = option.count { Text("\(count)").textStyle(.caption).opacity(isChosen ? 0.7 : 1) }
            }
            .foregroundStyle((isChosen ? palette.text : palette.textQuiet).color)
            .fixedSize()
            .frame(minHeight: Metrics.target)
            .overlay(alignment: .bottom) {
                if isChosen {
                    CutRectangle(corner: 1).fill(palette.text.color).frame(height: 2).padding(.bottom, 5).matchedGeometryEffect(id: "mark", in: marks)
                }
            }
            // The space between two words belongs to them, half each, or a short word would be hard to hit.
            .frame(minWidth: Metrics.target - Self.gap, alignment: .leading)
            .padding(.horizontal, Self.gap / 2)
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(option.count.map { "\(option.title), \($0)" } ?? option.title)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// A number with a way to take from it and a way to add to it.
struct StepLine: View {
    var name: String
    var detail: String
    var value: String
    /// Nothing where it cannot go any further.
    var less: (() -> Void)?
    var more: (() -> Void)?

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).textStyle(.body).foregroundStyle(palette.text.color)
                Text(detail).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                button(.minus, less)
                Text(value).textStyle(.bodyStrong).foregroundStyle(palette.text.color)
                    .contentTransition(.numericText())
                    .fixedSize()
                    .frame(minWidth: 48)
                button(.plus, more)
            }
            .animation(Motion.focus, value: value)
            // The marks line up with the edges of everything else, and their targets reach past them.
            .offset(x: typeSize.isAccessibilitySize ? -12 : 12)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(value)
        .accessibilityHint(detail)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: more?()
            case .decrement: less?()
            @unknown default: break
            }
        }
    }

    private func button(_ icon: Icon, _ step: (() -> Void)?) -> some View {
        Button {
            haptics?.tick()
            step?()
        } label: {
            IconView(icon, size: 20).foregroundStyle(palette.text.color)
                .frame(minWidth: Metrics.target, minHeight: Metrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .disabled(step == nil)
        .opacity(step == nil ? 0.3 : 1)
    }
}

/// What went wrong with something that was just tried, where it was tried.
struct ProblemLine: View {
    var problem: LoadFailure?

    @Environment(\.palette) private var palette

    var body: some View {
        if let problem {
            VStack(alignment: .leading, spacing: 2) {
                Text(problem.title).textStyle(.bodyStrong).foregroundStyle(palette.text.color)
                Text(problem.message).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 14)
            .accessibilityElement(children: .combine)
            .transition(.focus)
        }
    }
}
