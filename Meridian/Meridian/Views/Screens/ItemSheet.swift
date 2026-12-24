import SwiftUI

/// One thing on the trip. A flight has its route on the globe and the daylight along the way.
struct ItemSheet: View {
    @State private var model: ItemViewModel
    let root: RootViewModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize
    /// How far along the way is being looked at, 0 to 1.
    @State private var share = 0.0

    init(model: ItemViewModel, root: RootViewModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        (self.root, self.onClose) = (root, onClose)
    }

    var body: some View {
        BottomSheet(title: model.state.value?.item.title ?? (model.state.isLoading ? " " : "Details"), onDismissed: onClose) {
            SheetStage(model: model, height: 340) { bones } page: { page($0) }
        } footer: {
            if let content = model.state.value { footer(content) }
        }
        .task { await model.observe() }
    }

    private func page(_ content: ItemContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let gyro = content.gyro(at: share) {
                GyroView(state: gyro, diameter: 262, hasEntrance: true, label: "The route on the globe, \(content.facts.first?.value ?? "")")
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, Metrics.large)
            }
            times(content)
            if let strip = content.strip {
                LightStripView(strip: strip, wording: content.wording, isNext: content.isNext, share: content.item.kind.isTravel ? $share : nil,
                               reading: content.reading(at: share), ends: ends(content.item))
                    .padding(.top, 20)
            }
            if let light = content.light { Text(light).textStyle(.caption).foregroundStyle(palette.textQuiet.color).padding(.top, 10) }
            if let clocks = content.clocks { Text(clocks).textStyle(.bodyStrong).foregroundStyle(palette.text.color).padding(.top, 18) }
            if let problem = content.problem {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    IconView(.caution, size: 17).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                    Text(problem).textStyle(.bodyStrong)
                }
                .foregroundStyle(palette.text.color)
                .padding(.top, 14)
            }
            VStack(alignment: .leading, spacing: 0) { ForEach(content.facts) { FactRow(fact: $0) } }.padding(.top, 14)
        }
    }

    private func ends(_ item: TripItem) -> (String, String) {
        (Atlas.place(item.from)?.city ?? "", Atlas.place(item.to)?.city ?? "")
    }

    /// Both ends, each by its own clock.
    private func times(_ content: ItemContent) -> some View {
        let item = content.item, isStay = item.kind == .stay
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        return layout {
            end(isStay ? "Check in" : (item.kind.isTravel ? Atlas.place(item.from)?.name : "Starts"), item.start, content, isSign: content.isNext)
            end(isStay ? "Check out" : (item.kind.isTravel ? Atlas.place(item.to)?.name : "Ends"), item.end, content, isSign: false)
        }
    }

    private func end(_ name: String?, _ moment: Moment, _ content: ItemContent, isSign: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if isSign { SignPlate(time: content.wording.time(moment)) } else { ClockLabel(time: content.wording.time(moment), style: .title).foregroundStyle(palette.text.color) }
            }
            .frame(minHeight: 38)
            Text(name ?? "").textStyle(.body).foregroundStyle(palette.text.color)
            Text(Wording.shortDate(moment.day)).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func footer(_ content: ItemContent) -> some View {
        let item = content.item, isToBook = item.needsBooking && !item.isBooked
        return VStack(spacing: 0) {
            if isToBook { Button("Mark as booked") { book(true) }.buttonStyle(PrimaryButtonStyle()) }
            HStack(spacing: 0) {
                if item.needsBooking, item.isBooked {
                    CheckRow(title: "Booked", isDone: true) { book(false) }.accessibilityHint("Marks it as not booked")
                }
                QuietButton(title: "Edit", isAside: item.needsBooking && item.isBooked) { root.show(.itemForm(item.id, on: nil)) }
            }
        }
        .padding(.bottom, Metrics.hair)
    }

    private func book(_ isBooked: Bool) {
        haptics?.click()
        Task { await model.setBooked(isBooked) }
    }

    private var bones: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 60) {
                ForEach(["Heathrow", "Haneda"], id: \.self) { name in
                    VStack(alignment: .leading, spacing: 4) {
                        SkeletonBar("9:35 am", .title)
                        SkeletonBar(name, .body)
                        SkeletonBar("Wed 6 Jan", .caption)
                    }
                }
            }
            ForEach(["Distance and more", "Time to leave", "Reference"], id: \.self) { SkeletonBar($0, .body).frame(minHeight: 50) }.padding(.top, 20)
        }
    }
}

private struct FactRow: View {
    var fact: Fact

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        layout {
            Text(fact.title).textStyle(.body).foregroundStyle(palette.textQuiet.color).frame(minWidth: typeSize.isAccessibilitySize ? nil : 112, alignment: .leading)
            Text(fact.value).textStyle(.body).foregroundStyle(palette.text.color).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
        .padding(.vertical, 12)
        .hairline()
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Flight, dark") { PreviewStage(.plan, sheets: [.item(SampleTrips.flightID)]) }
#Preview("Flight, light") { PreviewStage(.plan, sheets: [.item(SampleTrips.flightID)], scheme: .light) }
#Preview("Flight, loading, dark") { PreviewStage(.plan, .loading, sheets: [.item(SampleTrips.flightID)]) }
#Preview("Flight, loading, light") { PreviewStage(.plan, .loading, sheets: [.item(SampleTrips.flightID)], scheme: .light) }
#Preview("Flight, error, dark") { PreviewStage(.plan, .error, sheets: [.item(SampleTrips.flightID)]) }
#Preview("Flight, error, light") { PreviewStage(.plan, .error, sheets: [.item(SampleTrips.flightID)], scheme: .light) }
#Preview("Stay, dark") { PreviewStage(.plan, sheets: [.item(SampleTrips.stayID)]) }
#Preview("Stay, light") { PreviewStage(.plan, sheets: [.item(SampleTrips.stayID)], scheme: .light) }
#Preview("Not booked, dark") { PreviewStage(.plan, sheets: [.item(SampleTrips.unbookedID)]) }
#Preview("Not booked, light") { PreviewStage(.plan, sheets: [.item(SampleTrips.unbookedID)], scheme: .light) }
#endif
