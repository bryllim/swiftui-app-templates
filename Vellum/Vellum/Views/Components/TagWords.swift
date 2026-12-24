import SwiftUI

/// A tag as a plain word. Chosen ones are dark with a line under them.
struct TagWord: View {
    let tag: String
    let isChosen: Bool
    let toggle: () -> Void
    @Shades private var shades

    var body: some View {
        Button(action: toggle) {
            Text(tag)
                .typeset(.label)
                .foregroundStyle(isChosen ? shades.strong : shades.soft)
                .padding(.vertical, 3)
                .overlay(alignment: .bottom) { Capsule().fill(isChosen ? shades.strong : .clear).frame(height: 1.5) }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(FadeButtonStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// Words set one after another, wrapping like text.
struct WordFlow: Layout {
    var spacing: CGFloat = 18

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let width = proposal.width ?? .infinity
        let frames = arrange(subviews, width: width)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for (view, frame) in zip(subviews, arrange(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var origin = CGPoint.zero, rowHeight: CGFloat = 0
        return subviews.map { view in
            var size = view.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if origin.x > 0, origin.x + size.width > width {
                origin = CGPoint(x: 0, y: origin.y + rowHeight)
                rowHeight = 0
            }
            defer {
                origin.x += size.width + spacing
                rowHeight = max(rowHeight, size.height)
            }
            return CGRect(origin: origin, size: size)
        }
    }
}

/// A single line to type on.
struct LineField: View {
    let glyph: Glyph
    let placeholder: String
    @Binding var text: String
    var submitLabel: SubmitLabel = .search
    var submit: () -> Void = {}
    @Shades private var shades

    var body: some View {
        HStack(spacing: Space.snug) {
            Icon(glyph, size: 22).foregroundStyle(shades.soft)
            TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(shades.soft))
                .typeset(.label)
                .foregroundStyle(shades.strong)
                .tint(shades.strong)
                .submitLabel(submitLabel)
                .onSubmit(submit)
            if !text.isEmpty {
                IconButton(glyph: .close, label: "Clear", size: 18) { text = "" }
            }
        }
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) { Rectangle().fill(shades.hairline).frame(height: 1) }
    }
}
