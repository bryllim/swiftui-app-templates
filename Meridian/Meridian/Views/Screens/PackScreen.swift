import SwiftUI

/// What goes in which bag. The innermost ring turns towards the others as things are packed.
struct PackScreen: View {
    let model: PackViewModel
    let root: RootViewModel

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The row that has been swiped open.
    @State private var open: Bag.Thing.ID?

    var body: some View {
        Group {
            switch model.state {
            case .empty:
                StateMessage(mood: .idle, title: "Nothing to pack for", message: "Plan a trip, and what to take is worked out from its length and season.",
                             actionTitle: "Plan a trip") { root.show(.tripForm(nil)) }
            case .failed(let failure):
                StateMessage(failure: failure, root: root) { await model.retry() }
            case .loading, .loaded:
                LoadingStage(isLoading: model.state.isLoading) { bones } content: {
                    if let content = model.state.value { page(content) }
                }
            }
        }
        .task { await model.observe() }
        .onChange(of: model.state.value?.gyro.mood) { old, new in
            if old == .planning, new == .aligned { haptics?.aligned() }
        }
    }

    private func page(_ content: PackContent) -> some View {
        VStack(spacing: 0) {
            ScreenTitle(title: content.title, onOpen: { root.show(.trips) }) {
                IconButton(icon: .plus, label: "Add something to pack") { root.show(.thing(nil, bag: nil)) }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    head(content)
                    if content.packed.total == 0 { nothing(content) }
                    ForEach(content.bags) { bag in section(bag) }
                    if !content.suggestions.isEmpty, content.packed.total > 0 { suggested(content) }
                    if !content.bags.isEmpty { QuietButton(title: "Add a bag") { root.show(.bag(nil)) }.padding(.top, Metrics.medium) }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.bottom, NavArc.headroom + Metrics.large)
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: Head

    private func head(_ content: PackContent) -> some View {
        let left = content.packed.left, isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            if content.packed.total > 0 {
                VStack(alignment: .leading, spacing: 0) {
                    Text(left == 0 ? "All" : "\(left)").textStyle(.display).foregroundStyle(palette.text.color)
                        .contentTransition(.numericText(value: Double(left)))
                        .animation(Motion.settle, value: left)
                        .padding(.top, -14).padding(.bottom, -12).padding(.leading, -4)
                    Text(left == 0 ? "packed" : "left to pack").textStyle(.heading).foregroundStyle(palette.textQuiet.color)
                }
                .accessibilityElement()
                .accessibilityLabel("\(content.packed.done) of \(content.packed.total) packed")
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            GyroView(state: content.gyro, diameter: content.packed.total == 0 ? 250 : 176, hasEntrance: true, label: content.gyro.mood.spoken)
                .frame(maxWidth: content.packed.total == 0 ? .infinity : nil)
        }
        .padding(.top, 6)
        .padding(.bottom, Metrics.small)
    }

    private func nothing(_ content: PackContent) -> some View {
        VStack(spacing: 0) {
            Text("Nothing on the list yet").textStyle(.title).foregroundStyle(palette.text.color).padding(.top, Metrics.medium).accessibilityAddTraits(.isHeader)
            if content.suggestions.isEmpty {
                Text("Add what you mean to take, and check it off as it goes in.").textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, 8)
                Button("Add something") { root.show(.thing(nil, bag: nil)) }.buttonStyle(PrimaryButtonStyle()).padding(.top, Metrics.large)
            } else {
                Text("\(content.suggestions.count) suggestions. \(content.reason)").textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, 8)
                Button("Start with the suggestions") { take(content.suggestions) }.buttonStyle(PrimaryButtonStyle()).padding(.top, Metrics.large)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    // MARK: Bags

    private func section(_ bag: Bag) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { root.show(.bag(bag.id)) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(bag.name).textStyle(.heading).foregroundStyle(palette.text.color)
                    Spacer(minLength: 0)
                    Text("\(bag.things.count(where: \.isPacked)) of \(bag.things.count)").textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                }
                .frame(minHeight: Metrics.target)
            }
            .buttonStyle(PressStyle())
            .accessibilityHint("Renames or removes this bag")
            .accessibilityAddTraits(.isHeader)
            if bag.things.isEmpty {
                Button { root.show(.thing(nil, bag: bag.id)) } label: {
                    HStack(spacing: 14) {
                        GyroMark(.idle, diameter: 46)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Nothing in this bag").textStyle(.body).foregroundStyle(palette.text.color)
                            Text("Add something").textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 64)
                }
                .buttonStyle(PressStyle())
            }
            ForEach(bag.things) { thing in row(thing, in: bag) }
        }
        .padding(.top, Metrics.large)
    }

    private func row(_ thing: Bag.Thing, in bag: Bag) -> some View {
        let change = { root.show(.thing(thing.id, bag: bag.id)) }, remove = { _ = Task { await model.remove(thing) } }
        return SwipeRow(id: thing.id, open: $open, actions: [RowAction(title: "Change", perform: change), RowAction(title: "Remove", perform: remove)]) {
            HStack(spacing: 0) {
                CheckRow(title: thing.name, isDone: thing.isPacked) { Task { await model.toggle(thing.id) } }
                    .accessibilityLabel(thing.count > 1 ? "\(thing.name), \(thing.count)" : thing.name)
                    .accessibilityAction(named: "Change", change)
                    .accessibilityAction(named: "Remove", remove)
                Button(action: change) {
                    Text("\(thing.count)").textStyle(.body).foregroundStyle(palette.textQuiet.color).frame(minWidth: Metrics.target, minHeight: Metrics.target, alignment: .trailing)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Change \(thing.name)")
            }
        }
        .hairline(leading: 40)
    }

    // MARK: Suggestions

    private func suggested(_ content: PackContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Suggested").textStyle(.heading).foregroundStyle(palette.text.color).frame(minHeight: Metrics.target).accessibilityAddTraits(.isHeader)
            Text(content.reason).textStyle(.caption).foregroundStyle(palette.textQuiet.color).padding(.bottom, 6)
            ForEach(content.suggestions) { suggestion in
                Button { take([suggestion]) } label: {
                    HStack(spacing: 14) {
                        IconView(.plus, size: 20).foregroundStyle(palette.outline.color).frame(width: 26)
                        Text(suggestion.name).textStyle(.body).foregroundStyle(palette.text.color)
                        Spacer(minLength: 0)
                        Text("\(suggestion.count)").textStyle(.body).foregroundStyle(palette.textQuiet.color)
                    }
                    .frame(minHeight: 50)
                    .hairline(leading: 40)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Add \(suggestion.name), \(suggestion.count)")
            }
        }
        .padding(.top, Metrics.wide)
    }

    private func take(_ suggestions: [Packing.Suggestion]) {
        haptics?.click()
        Task { await model.take(suggestions) }
    }

    private var bones: some View {
        VStack(alignment: .leading, spacing: 0) {
            SkeletonBar("Japan", .title).frame(minHeight: Metrics.target)
            SkeletonBar("10", .display).padding(.top, 30)
            SkeletonBar("left to pack", .heading).padding(.bottom, 40)
            SkeletonBar("Carry-on", .heading).padding(.top, Metrics.large).frame(minHeight: Metrics.target)
            ForEach(["Passport and cards", "Charger and adapter", "Headphones", "Book", "Eye mask", "Warm socks"], id: \.self) {
                SkeletonBar($0, .body).frame(minHeight: 50).padding(.leading, 40)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, Metrics.margin)
    }
}

#if DEBUG
#Preview("Pack, dark") { PreviewStage(.pack) }
#Preview("Pack, light") { PreviewStage(.pack, scheme: .light) }
#Preview("Pack, loading, dark") { PreviewStage(.pack, .loading) }
#Preview("Pack, loading, light") { PreviewStage(.pack, .loading, scheme: .light) }
#Preview("Pack, empty, dark") { PreviewStage(.pack, .empty) }
#Preview("Pack, empty, light") { PreviewStage(.pack, .empty, scheme: .light) }
#Preview("Pack, error, dark") { PreviewStage(.pack, .error) }
#Preview("Pack, error, light") { PreviewStage(.pack, .error, scheme: .light) }
#Preview("Pack, done, dark") { PreviewStage(.pack, when: .ready) }
#Preview("Pack, done, light") { PreviewStage(.pack, when: .ready, scheme: .light) }
#endif
