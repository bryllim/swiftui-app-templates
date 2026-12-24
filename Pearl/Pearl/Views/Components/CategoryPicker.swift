import SwiftUI

/// Categories as one row of icons. The chosen one opens to show its name; the rest wait at half strength.
struct CategoryPicker: View {
    let categories: [Category]
    @Binding var selection: UUID?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    // At the largest sizes an icon alone asks too much, so every name shows.
                    ForEach(categories) { choice($0, showsName: $0.id == selection || typeSize.isAccessibilitySize).id($0.id) }
                }
                .padding(.horizontal, Space.edge - 12)
                .choiceGroup("Category")
            }
            .scrollIndicators(.hidden)
            .onChange(of: selection) { _, id in
                guard let id else { return }
                withAnimation(Motion.touch.animation(reduced: reduceMotion)) { scroller.scrollTo(id, anchor: anchor) }
            }
            .onAppear { if let selection { scroller.scrollTo(selection, anchor: anchor) } }
        }
        .sensoryFeedback(Haptic.tick, trigger: selection)
    }

    /// With names showing, one category can fill the row, so the chosen one is brought to the front.
    private var anchor: UnitPoint? { typeSize.isAccessibilitySize ? .leading : nil }

    private func choice(_ category: Category, showsName: Bool) -> some View {
        let isSelected = category.id == selection
        return Button {
            withAnimation(Motion.touch.animation(reduced: reduceMotion)) { selection = isSelected ? nil : category.id }
        } label: {
            HStack(spacing: 9) {
                Icon(symbol: category.symbol)
                if showsName { Text(category.name).typeStyle(.label).fixedSize() }
            }
            .foregroundStyle(isSelected ? Palette.ink : Palette.inkSoft)
            .padding(.horizontal, 11)
            .frame(minHeight: Space.target)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(category.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("Categories") {
    @Previewable @State var selection: UUID? = Category.groceries.id
    CategoryPicker(categories: Category.starters, selection: $selection)
        .foregroundStyle(Palette.ink)
        .background(Palette.sheet)
}
