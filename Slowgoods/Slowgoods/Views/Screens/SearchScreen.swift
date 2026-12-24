import SwiftUI

/// Search. What is typed is the title of the page, and the answers are the objects themselves.
struct SearchScreen: View {
    @Bindable var model: SearchViewModel
    let open: OpenProduct
    @FocusState private var isTyping: Bool
    @Environment(\.motion) private var motion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if model.showsFilters { filters.transition(.blurFade) }
                switch model.state {
                case .loading:
                    VStack(alignment: .leading, spacing: 0) {
                        if model.isIdle, !model.showsFilters { recent(StandIn.searches) }
                        wall(StandIn.found(by: model.filter))
                    }
                    .standIn("Loading the catalogue")
                case .empty: nothing.transition(.opacity)
                case .failed(let fault): StatePanel(fault: fault, about: "the catalogue") { Task { await model.load() } }
                case .loaded(let products):
                    if model.isIdle, !model.recent.isEmpty, !model.showsFilters { recent(model.recent).transition(.blurFade) }
                    wall(products)
                }
            }
            .animation(motion(Motion.settle), value: model.isIdle)
            .animation(motion(Motion.settle), value: model.recent)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .top, spacing: 0) { bar }
        .background(.ground)
        .task { await model.load() }
    }

    // MARK: Asking

    private var bar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                TextField("", text: $model.filter.text, prompt: Text("Search").foregroundStyle(.typeSoft))
                    .textFieldStyle(.plain)
                    .type(.word)
                    .foregroundStyle(.type)
                    .tint(Tone.type)
                    .focused($isTyping)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onSubmit(model.remember)
                    .accessibilityLabel("Search the shop")
                    .accessibilityAddTraits(.isSearchField)
                if !model.filter.text.isEmpty {
                    IconButton(.close, label: "Clear search") { model.filter.text = "" }.padding(.trailing, -12)
                }
            }
            .frame(minHeight: 62)
            Rectangle().fill(isTyping ? Tone.type : .rule).frame(height: 1)
            HStack {
                Text(count).type(.figure).foregroundStyle(.typeSoft).contentTransition(.numericText())
                    .animation(motion(Motion.nudge), value: count)
                Spacer(minLength: 12)
                TextChoice(title: model.filter.activeCount > 0 ? "Filters, \(model.filter.activeCount)" : "Filters", isChosen: model.showsFilters, isToggle: true) {
                    isTyping = false
                    withAnimation(motion(Motion.settle)) { model.showsFilters.toggle() }
                }
            }
            .opacity(model.state.fault == nil && !model.state.isLoading ? 1 : 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .background { PageFade(edge: .top, depth: 20).padding(.bottom, -20) }
    }

    private var count: String {
        let found = model.state.value?.count ?? 0
        return found == 0 ? "Nothing found" : found == 1 ? "1 object" : "\(found) objects"
    }

    private func recent(_ searches: [String]) -> some View {
        VStack(spacing: 0) {
            ForEach(searches, id: \.self) { words in
                HStack(spacing: 0) {
                    Button { model.repeatSearch(words) } label: {
                        HStack(spacing: 14) {
                            IconView(.search, size: 18)
                            Text(words).type(.heading).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 48)
                        .contentShape(.rect)
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityLabel("Search again for \(words)")
                    IconButton(.close, label: "Forget \(words)") { model.forget(words) }.padding(.trailing, -12).opacity(0.6)
                }
                .transition(.opacity)
            }
        }
        .foregroundStyle(.type)
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 14)
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 18) {
            group("Category", Category.allCases, name: \.name) { model.filter.categories.contains($0) } choose: { model.toggle($0) }
            group("Finish", ShopFilter.finishes, name: \.name) { model.filter.finishes.contains($0) } choose: { model.toggle($0) }
            group("Price", ShopFilter.ceilings, name: { "Up to \($0.tag)" }) { model.filter.ceiling == $0 } choose: { model.toggle(ceiling: $0) }
            group("Sort", ShopFilter.Sort.allCases, name: \.name) { model.filter.sort == $0 } choose: { model.filter.sort = $0 }
            TextChoice(title: "In stock only", isChosen: model.filter.inStockOnly, isToggle: true) { model.filter.inStockOnly.toggle() }
            if model.filter.isActive {
                Button("Clear filters") { withAnimation(motion(Motion.settle)) { model.filter.clearFilters() } }.buttonStyle(TextButtonStyle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 32)
    }

    private func group<Value: Hashable>(_ title: String, _ values: [Value], name: @escaping (Value) -> String,
                                        isOn: @escaping (Value) -> Bool, choose: @escaping (Value) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).type(.label).foregroundStyle(.typeSoft)
            WrapLayout(spacing: 0) {
                ForEach(values, id: \.self) { value in
                    TextChoice(title: name(value), isChosen: isOn(value), isToggle: true) { choose(value) }.padding(.trailing, 20)
                }
            }
        }
    }

    // MARK: Answers

    private func wall(_ products: [Product]) -> some View {
        ObjectWall(items: products.compactMap { product in model.filter.pictured(product).map { .init(product: product, variant: $0) } }) { key, frame in
            model.remember()
            isTyping = false
            open(key, frame)
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 56)
    }

    /// The words that found nothing are already on screen, as large as they come.
    private var nothing: some View {
        StatePanel(mood: .empty, message: nothingMessage, actionTitle: model.isIdle ? nil : "Clear search") {
            withAnimation(motion(Motion.settle)) { model.startOver() }
        }
    }

    private var nothingMessage: String {
        let words = model.filter.text.trimmingCharacters(in: .whitespaces)
        if words.isEmpty, !model.filter.isActive { return "The shop is empty at the moment." }
        if words.isEmpty { return "Nothing fits all of those filters." }
        return model.filter.isActive ? "Try fewer filters, or another word." : "Try a material, a maker or a room."
    }
}

#Preview("Loaded") { SearchScreen(model: SearchViewModel(repository: PreviewShop.repository())) { _, _ in }.background(.ground) }
#Preview("Loading") { SearchScreen(model: SearchViewModel(repository: PreviewShop.repository(PreviewShop.loading))) { _, _ in }.background(.ground) }
#Preview("Empty") { SearchScreen(model: SearchViewModel(repository: PreviewShop.repository(), filter: ShopFilter(text: "umbrella"))) { _, _ in }.background(.ground) }
#Preview("Error") { SearchScreen(model: SearchViewModel(repository: PreviewShop.repository(PreviewShop.failed))) { _, _ in }.background(.ground) }
