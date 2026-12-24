import SwiftUI

/// The few things worth setting, each one a reading: the unit, the bar and the rest. With nothing logged yet it says
/// so, and the controls work all the same: the first set is the one they matter most for.
struct SettingsScreen: View {
    @State var viewModel: SettingsViewModel
    var changed: () -> Void = {}
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                SettingsSkeleton()
            case .failed(let failure):
                FailurePanel(failure: failure) { await viewModel.load() }
            case .empty:
                controls(viewModel.preferences, hasLogged: false)
            case .loaded(let preferences):
                controls(preferences, hasLogged: true)
            }
        }
        .foregroundStyle(palette.ink.color)
        .task { await viewModel.load() }
    }

    private func controls(_ preferences: Preferences, hasLogged: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                SheetHeader(title: "Settings")
                if let notice = viewModel.notice { NoticeLine(text: notice) }
                if !hasLogged { NothingLogged().padding(.bottom, 6) }
                section("Units", note: "Sets keep the unit you lifted them in. Everything else is converted to show.") {
                    FigureChoice(options: WeightUnit.allCases.map { ($0, $0.symbol, $0.name) }, selection: preferences.unit) { unit in
                        apply { await viewModel.setUnit(unit) }
                    }
                }
                section("Bar", note: "The empty bar, in \(preferences.unit.name.lowercased()). Plates are worked out from it.") {
                    FigureChoice(options: Preferences.barChoices(for: preferences.unit).map { bar in
                        (bar, WeightFormat.number(bar, in: bar.unit), WeightFormat.text(bar, in: bar.unit))
                    }, selection: preferences.bar) { bar in
                        apply { await viewModel.setBar(bar) }
                    }
                }
                section("Rest", note: "For lifts you add from now on. Each lift can have its own.") { rest(preferences.restForNewLifts) }
                KlangToggle(title: "Tell me when rest is over", detail: "A notification, when Klang is not on screen.",
                            isOn: preferences.alertsWhenRestEnds) { on in
                    apply { await viewModel.setAlerts(on) }
                }
            }
            .sheetPage()
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
    }

    private func section(_ title: String, note: String, @ViewBuilder control: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).type(.strong).accessibilityAddTraits(.isHeader)
            control()
            Text(note).type(.label).foregroundStyle(palette.inkSoft.color).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rest(_ seconds: TimeInterval) -> some View {
        HStack(spacing: 0) {
            Text(DurationFormat.clock(Int(seconds))).type(.reading).lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(motion.isReduced ? .opacity : .numericText(value: seconds))
                .animation(motion.swap, value: seconds)
            Spacer(minLength: 16)
            key(.minus, -1)
            key(.plus, 1)
        }
        .frame(minHeight: 52)
        .sensoryFeedback(.selection, trigger: seconds)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rest for new lifts")
        .accessibilityValue(DurationFormat.spoken(Int(seconds)))
        .accessibilityAdjustableAction { direction in apply { await viewModel.changeRest(by: direction == .increment ? 1 : -1) } }
    }

    private func key(_ icon: Icon, _ step: Int) -> some View {
        IconButton(icon: icon, label: "") { apply { await viewModel.changeRest(by: step) } }
            .frame(width: 52).buttonRepeatBehavior(.enabled).padding(.trailing, step > 0 ? -14 : 0)
    }

    private func apply(_ change: @escaping () async -> Void) {
        Task {
            await change()
            changed()
        }
    }
}

private struct SettingsSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Bone(width: 130, height: 24).padding(.top, 10)
            ForEach([2, 3, 1], id: \.self) { choices in
                Bone(width: 40, height: 14).padding(.top, 36)
                HStack(spacing: 26) { ForEach(0..<choices, id: \.self) { _ in Bone(width: 64, height: 34) } }.padding(.top, 14)
                Bone(width: 260, height: 12).padding(.top, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheetPage()
        .loading()
    }
}

/// A cold weight, and what that means for the settings below it.
private struct NothingLogged: View {
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 18) {
            MassView(state: .cold, diameter: 60, isLive: false)
            VStack(alignment: .leading, spacing: 3) {
                Text("Nothing logged yet").type(.strong)
                Text("These settings apply from your first set.").type(.label).foregroundStyle(palette.inkSoft.color)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Populated") { SettingsScreen(viewModel: SettingsViewModel(context: .demo())) }
#Preview("Populated, pounds") { SettingsScreen(viewModel: SettingsViewModel(context: .demo(unit: .pounds))) }
#Preview("Empty") { SettingsScreen(viewModel: SettingsViewModel(context: .demo(.empty))) }
#Preview("Loading") { SettingsScreen(viewModel: SettingsViewModel(context: .demo(.loading))) }
#Preview("Error") { SettingsScreen(viewModel: SettingsViewModel(context: .demo(.error))) }
