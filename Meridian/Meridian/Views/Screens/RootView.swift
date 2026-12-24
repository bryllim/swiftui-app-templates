import SwiftUI

/// The screen that is up, with the arc at its foot, and whatever lies over them.
struct RootView: View {
    let app: AppEnvironment

    @Environment(\.palette) private var palette

    var body: some View {
        @Bindable var root = app.root
        ZStack {
            screens(tab: $root.tab).hiddenFromVoiceOver(!root.sheets.isEmpty)
            ForEach(root.sheets) { sheet in
                SheetHost(sheet: sheet, app: app)
                    .hiddenFromVoiceOver(sheet != root.sheets.last)
                    .zIndex(Double(root.sheets.firstIndex(of: sheet) ?? 0) + 1)
            }
        }
        .notices(on: app.desk.board, foot: NavArc.face)
        .background { TouchSensor().accessibilityHidden(true) }
        .background { palette.ground.color.ignoresSafeArea() }
        .environment(\.haptics, app.haptics)
        .task { await root.observe() }
        .onChange(of: root.settings.hapticsEnabled, initial: true) { _, isOn in app.haptics.isEnabled = isOn }
        .onChange(of: app.desk.chosen) { Task { await app.reload() } }
    }

    private func screens(tab: Binding<AppTab>) -> some View {
        ZStack {
            switch tab.wrappedValue {
            case .now: NowScreen(model: app.now, root: app.root).transition(.blurFade)
            case .plan: PlanScreen(model: app.plan, root: app.root).transition(.blurFade)
            case .pack: PackScreen(model: app.pack, root: app.root).transition(.blurFade)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: NavArc.face)
                .overlay(alignment: .bottom) { foot(tab: tab) }
        }
        // The arc stays where it is while something over it is being typed in.
        .ignoresSafeArea(.keyboard)
    }

    /// The arc, over a fade that takes the page out before it reaches the metal.
    private func foot(tab: Binding<AppTab>) -> some View {
        NavArc(tab: tab)
            .padding(.top, -NavArc.headroom)
            .background {
                LinearGradient(stops: [.init(color: palette.ground.opacity(0).color, location: 0), .init(color: palette.ground.opacity(0.92).color, location: 0.5),
                                       .init(color: palette.ground.color, location: 1)], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -44)
                    .allowsHitTesting(false)
            }
            .ignoresSafeArea(edges: .bottom)
    }
}

/// Makes the right sheet, and takes it off the stack once it has gone.
private struct SheetHost: View {
    var sheet: Sheet
    let app: AppEnvironment

    var body: some View {
        let close = { app.root.close(sheet) }
        switch sheet {
        case .trips: TripsSheet(model: TripsViewModel(desk: app.desk), root: app.root, onClose: close)
        case .tripForm(let id): TripFormSheet(model: TripFormModel(desk: app.desk, id: id), root: app.root, onClose: close)
        case .item(let id): ItemSheet(model: ItemViewModel(desk: app.desk, id: id), root: app.root, onClose: close)
        case .itemForm(let id, let day): ItemFormSheet(model: ItemFormModel(desk: app.desk, id: id, day: day), root: app.root, onClose: close)
        case .papers: PapersSheet(model: PapersViewModel(desk: app.desk), onClose: close)
        case .bag(let id): BagSheet(model: BagFormModel(desk: app.desk, id: id), onClose: close)
        case .thing(let id, let bag): ThingSheet(model: ThingFormModel(desk: app.desk, id: id, bag: bag), pack: app.pack, onClose: close)
        case .money: MoneySheet(model: MoneyViewModel(desk: app.desk), root: app.root, onClose: close)
        case .expense(let id): ExpenseSheet(model: ExpenseFormModel(desk: app.desk, id: id), onClose: close)
        case .converter: ConverterSheet(model: ConverterModel(desk: app.desk), onClose: close)
        case .startOver: StartOverSheet(root: app.root, onClose: close)
        case .settings: SettingsSheet(model: SettingsViewModel(desk: app.desk), onClose: close)
        }
    }
}

#if DEBUG
#Preview("Now, dark") { PreviewStage(.now) }
#Preview("Now, light") { PreviewStage(.now, scheme: .light) }
#endif
