import SwiftUI

/// Something to press at the end of a page: a line of words, with a hairline above it.
struct LineRow: View {
    var title: String
    var action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            Text(title).textStyle(.body).foregroundStyle(palette.text.color)
                .multilineTextAlignment(.leading)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        }
        .buttonStyle(PressStyle())
        .overlay(alignment: .top) { Rectangle().fill(palette.hairline.color).frame(height: 1) }
    }
}

/// A quiet heading over a group of choices.
struct ChoiceGroup<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
