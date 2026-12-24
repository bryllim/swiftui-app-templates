import SwiftUI

/// How numbers are shown, and where the weather comes from.
struct SettingsSheet: View {
    var model: SettingsViewModel
    var onDismissed: () -> Void
    var onAdd: () -> Void
    var onStartOver: () -> Void

    @Environment(\.haptics) private var haptics

    var body: some View {
        BottomSheet(title: "Settings", detents: [.upTo(0.94)], onDismissed: onDismissed) {
            VStack(alignment: .leading, spacing: 0) {
                switch model.state {
                case .loading: SettingsWaiting()
                case .failed(let failure):
                    VStack(alignment: .leading, spacing: 10) {
                        CloudMark(mood: .lost, width: 200).frame(maxWidth: .infinity).padding(.vertical, 14)
                        Text(failure.title).typeStyle(.title).accessibilityAddTraits(.isHeader)
                        Text(failure.message).typeStyle(.body)
                        PrimaryButton(title: "Try again") { Task { await model.load() } }.padding(.top, 18)
                        if failure.canStartOver { QuietButton(title: "Start with no places", action: onStartOver) }
                    }
                    .onAppear { haptics?.refused() }
                case .loaded(let content): choices(content)
                case .empty: EmptyView()
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .task { await model.load() }
    }

    private func choices(_ content: SettingsViewModel.Content) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            if let notice = model.notice { Text(notice).typeStyle(.caption) }
            VStack(alignment: .leading, spacing: 20) {
                UnitChoice(title: "Temperature", options: TemperatureUnit.allCases, chosen: content.units.temperature, name: { $0 == .celsius ? "Celsius" : "Fahrenheit" }) { set(\.temperature, $0) }
                UnitChoice(title: "Wind", options: WindUnit.allCases, chosen: content.units.wind, name: \.symbol, spoken: \.name) { set(\.wind, $0) }
                UnitChoice(title: "Pressure", options: PressureUnit.allCases, chosen: content.units.pressure, name: { $0 == .hectopascals ? "hPa" : "inHg" }, spoken: { $0 == .hectopascals ? "hectopascals" : "inches of mercury" }) { set(\.pressure, $0) }
                UnitChoice(title: "Rain", options: RainUnit.allCases, chosen: content.units.rain, name: \.symbol, spoken: { $0 == .millimetres ? "millimetres" : "inches" }) { set(\.rain, $0) }
            }
            if let sample = content.sample {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(sample.place) now").typeStyle(.button)
                    Text(sample.text).typeStyle(.body).monospacedDigit().contentTransition(.opacity)
                }
                .accessibilityElement(children: .combine)
            } else {
                HStack(spacing: 16) {
                    CloudMark(mood: .fair, width: 84)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Add a place to see your units in use.").typeStyle(.body)
                        Button(action: onAdd) { Text("Add a place").typeStyle(.button).underline().frame(minHeight: Metrics.target).contentShape(.rect) }.buttonStyle(PressStyle())
                    }
                }
            }
            Rectangle().frame(height: 1).opacity(0.14)
            VStack(alignment: .leading, spacing: 6) {
                Text("This is sample weather").typeStyle(.button).accessibilityAddTraits(.isHeader)
                Text("The app makes it up from the place, the date and the hour. It is not a forecast, so please do not plan by it. The sun, the moon and the clocks are real.").typeStyle(.body)
            }
        }
    }

    private func set<Unit: Sendable & Equatable>(_ unit: WritableKeyPath<Units, Unit> & Sendable, _ value: Unit) {
        haptics?.tick()
        Task { await model.set(unit, to: value) }
    }
}

/// One unit to choose: its name, and the choices side by side with a line under the one in use.
private struct UnitChoice<Unit: Hashable>: View {
    var title: String
    var options: [Unit]
    var chosen: Unit
    var name: (Unit) -> String
    var spoken: ((Unit) -> String)?
    var choose: (Unit) -> Void

    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var mark

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 18))
        VStack(alignment: .leading, spacing: 0) {
            Text(title).typeStyle(.caption).opacity(Ink.quiet)
            layout {
                ForEach(options, id: \.self) { option in
                    Button { choose(option) } label: {
                        Text(name(option)).typeStyle(option == chosen ? .button : .body)
                            .opacity(option == chosen ? 1 : Ink.quiet)
                            .padding(.vertical, 4)
                            .overlay(alignment: .bottom) { if option == chosen { Capsule().frame(height: 1.5).matchedGeometryEffect(id: "chosen", in: mark) } }
                            .frame(minWidth: Metrics.target, minHeight: Metrics.target, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(spoken?(option) ?? name(option))
                    .accessibilityAddTraits(option == chosen ? .isSelected : [])
                }
            }
        }
        .animation(environment.motion(Motion.settle), value: chosen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

private struct SettingsWaiting: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(["Temperature", "Wind", "Pressure", "Rain"], id: \.self) { title in
                VStack(alignment: .leading, spacing: 0) {
                    BarText(title, style: .caption)
                    HStack(spacing: 18) {
                        BarText("Celsius", style: .body)
                        BarText("Fahrenheit", style: .body)
                    }
                    .frame(minHeight: Metrics.target)
                }
            }
            BarText("Lisbon now", style: .button)
            BarText("18°, wind 14 km/h, 1016 hPa", style: .body)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .waiting("Fetching your settings")
    }
}

#if DEBUG
#Preview("Settings") { PreviewStage(screen: .settings) }
#Preview("Settings, light") { PreviewStage(screen: .settings, scheme: .light) }
#Preview("No places") { PreviewStage(.empty, screen: .settings) }
#Preview("Loading") { PreviewStage(.loading, screen: .settings) }
#Preview("Error, light") { PreviewStage(.error, screen: .settings, scheme: .light) }
#endif
