import SwiftUI

/// Every place the app knows, found by typing part of a name, a country or an airport's three letters.
struct PlaceSearch: View {
    /// Offered before anything is typed.
    var nearby: [Place]
    var onChoose: (Place) -> Void

    @State private var text = ""
    @FocusState private var isTyping: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        let isBlank = text.trimmed.isEmpty, found = isBlank ? nearby : Array(Atlas.search(text).prefix(40))
        VStack(alignment: .leading, spacing: 0) {
            FieldRow(title: "Find", text: $text, prompt: "City, country or airport code", entry: .search).focused($isTyping)
            if found.isEmpty, !isBlank {
                SheetMessage(mood: .idle, title: "No “\(text.trimmed)” here", message: "Meridian knows \(Atlas.places.count) cities and airports. Try the nearest large one.")
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(found) { place in
                    Button { onChoose(place) } label: { row(place) }.buttonStyle(PressStyle())
                }
            }
        }
        .onAppear { isTyping = true }
    }

    private func row(_ place: Place) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(place.name).textStyle(.body).foregroundStyle(palette.text.color)
                Text(place.city == place.name ? place.country : "\(place.city), \(place.country)").textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            }
            Spacer(minLength: 0)
            if place.isAirport { Text(place.id).textStyle(.bodyStrong).foregroundStyle(palette.textQuiet.color) }
        }
        .padding(.vertical, 9)
        .frame(minHeight: 56)
        .hairline()
        .accessibilityElement(children: .combine)
    }
}

/// The currencies the converter has a rate for.
struct CurrencyList: View {
    var chosen: String
    var onChoose: (String) -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Currency.all) { currency in
                Button { onChoose(currency.code) } label: {
                    HStack(spacing: 14) {
                        Text(currency.name).textStyle(.body).foregroundStyle(palette.text.color).frame(maxWidth: .infinity, alignment: .leading)
                        if currency.code == chosen { IconView(.check, size: 18).foregroundStyle(palette.text.color) }
                        Text(currency.code).textStyle(.bodyStrong).foregroundStyle(palette.textQuiet.color)
                    }
                    .frame(minHeight: 50)
                    .hairline()
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(currency.code == chosen ? [.isSelected] : [])
            }
        }
    }
}
