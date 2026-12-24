import SkyEngine
import SwiftUI

/// Finds a city and follows it. The home screen then opens on its sky.
struct SearchSheet: View {
    @Bindable var model: SearchViewModel
    var onDismissed: () -> Void
    /// Called once a city has been followed and is ready to be shown.
    var onChosen: () -> Void

    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        BottomSheet(title: "Add a place", detents: [.upTo(0.94)], onDismissed: onDismissed) {
            VStack(alignment: .leading, spacing: 0) {
                field
                if let notice = model.notice {
                    Text(notice).typeStyle(.caption).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                }
                results.padding(.top, 10)
            }
            // The sheet keeps its height however few cities match, so the field stays under the finger.
            .frame(minHeight: 640, alignment: .top)
        }
        .task { await model.load() }
    }

    private var field: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                IconView(.search, size: 22)
                TextField("City or country", text: $model.query, prompt: Text(typeSize.isAccessibilitySize ? "City" : "City or country").foregroundStyle(.secondary))
                    .textFieldStyle(.plain)
                    .typeStyle(.body)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .frame(minHeight: Metrics.target)
                if !model.query.isEmpty { IconButton(icon: .close, label: "Clear") { model.query = "" }.padding(.trailing, -10) }
            }
            Rectangle().frame(height: 1).opacity(0.30)
        }
    }

    @ViewBuilder
    private var results: some View {
        switch model.state {
        case .loading: SearchWaiting()
        case .loaded(let cities):
            LazyVStack(spacing: 0) { ForEach(cities) { city in CityRow(city: city, clock: model.clock(city), isFollowed: model.followed.contains(city.id)) { choose(city) } } }
        case .empty: nothing
        case .failed(let failure):
            answer(.lost, failure.title, failure.message, action: "Try again") { Task { await model.load() } }.onAppear { haptics?.refused() }
        }
    }

    private var nothing: some View {
        answer(.clear, "No city by that name", "Cirrus knows \(model.count) larger cities. Try the nearest one.", action: "Show them all") { model.query = "" }
    }

    private func answer(_ mood: Portrait.Mood, _ title: String, _ text: String, action: String, perform: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CloudMark(mood: mood, width: 200).frame(maxWidth: .infinity).padding(.vertical, 14)
            Text(title).typeStyle(.title).accessibilityAddTraits(.isHeader)
            Text(text).typeStyle(.body)
            PrimaryButton(title: action, action: perform).padding(.top, 18)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func choose(_ city: Place) {
        Task {
            guard await model.choose(city) else {
                haptics?.refused()
                return
            }
            haptics?.settle()
            onChosen()
        }
    }
}

private struct CityRow: View {
    var city: Place
    var clock: String
    var isFollowed: Bool
    var action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(city.name).typeStyle(.body)
                    Text(city.region).typeStyle(.caption).opacity(Ink.quiet)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text(isFollowed ? "In your places" : clock).typeStyle(.caption).monospacedDigit().opacity(Ink.quiet)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(city.name), \(city.region)")
        .accessibilityValue(isFollowed ? "In your places" : clock)
        .accessibilityHint(isFollowed ? "Opens it" : "Adds it and opens it")
    }
}

private struct SearchWaiting: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(["Amsterdam", "Bangkok", "Cape Town", "Edinburgh", "Istanbul", "Kathmandu", "Lisbon", "Montréal"], id: \.self) { name in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        BarText(name, style: .body)
                        BarText("South Africa", style: .caption)
                    }
                    Spacer()
                    BarText("12:40 pm", style: .caption)
                }
                .padding(.vertical, 10)
                .frame(minHeight: 58)
            }
        }
        .waiting("Fetching the cities")
    }
}

#if DEBUG
#Preview("Search") { PreviewStage(screen: .search) }
#Preview("Search, light") { PreviewStage(screen: .search, scheme: .light) }
#Preview("Nothing found") { PreviewStage(screen: .search, query: "Atlantis") }
#Preview("Loading") { PreviewStage(.loading, screen: .search) }
#Preview("Error, light") { PreviewStage(.error, screen: .search, scheme: .light) }
#endif
