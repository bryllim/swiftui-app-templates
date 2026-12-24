import SwiftUI

/// Records standing in a row, the name of the one facing you, and what is on it. Swipe across to turn to another, pull the
/// record down to play it, or scroll to read on: the room goes up and the sleeve notes follow. Home and Mixes are both this.
struct ShelfPage<Details: View>: View {
    var albums: [Album]
    var looks: [RecordLook]
    @Binding var facing: Int
    var layout: StageLayout
    /// How far the player has opened over this.
    var lift: Double
    /// The record that is on the deck, and so not on the shelf.
    var taken: Album.ID?
    var isPlaying = false
    /// How much of the foot of the screen belongs to the rim.
    var bottomSpace: CGFloat
    @Binding var pull: CGFloat
    @Binding var scroll: CGFloat
    var play: (Album) -> Void
    /// For the record that is already on the deck.
    var toggle: () -> Void
    var more: (() -> Void)?
    @ViewBuilder var details: (Album) -> Details

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @State private var position = 0.0
    @State private var start: Double?
    @State private var isPulling: Bool?

    private var current: Album? { albums.indices.contains(facing) ? albums[facing] : nil }
    private var isTaken: Bool { current != nil && current?.id == taken }

    var body: some View {
        let walked = min(max(scroll / (layout.shelfRadius * 1.3), 0), 1)
        ZStack(alignment: .top) {
            // The lamp is left behind as the page goes up, before the record would reach the words at the top.
            ShelfRow(looks: looks, layout: layout, position: position, pull: pull, presence: max(1 - lift * 1.5, 0) * (1 - walked * walked),
                     taken: taken.flatMap { id in albums.firstIndex { $0.id == id } })
                .offset(y: -max(scroll, 0))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    touch
                    title
                    if let current {
                        // Only a fade: blurring a whole page of rows for every record that goes by costs too much.
                        details(current).id(current.id).transition(.opacity)
                            .padding(.horizontal, StageLayout.margin).padding(.top, 20)
                    }
                }
                .padding(.bottom, bottomSpace + 24)
                .background(alignment: .top) {
                    Color.clear.frame(height: 0).onGeometryChange(for: CGFloat.self, of: { -$0.frame(in: .named("page")).minY }) { scroll = $0 }
                }
                .animation(environment.motion(Motion.fade), value: current?.id)
            }
            .coordinateSpace(.named("page"))
            .scrollIndicators(.hidden)
            .scrollDisabled(lift > 0)
            .mask { PageFade(layout: layout, bottomSpace: bottomSpace) }
            .fade(lift, from: 0.35, to: 0)
        }
        .onAppear { position = Double(facing) }
        .onDisappear { scroll = 0 }
        .onChange(of: facing) { _, new in
            if start == nil { withAnimation(environment.motion(Motion.settle)) { position = Double(new) } }
        }
        .onChange(of: albums.count) { withAnimation(environment.motion(Motion.settle)) { position = Double(facing) } }
    }

    // MARK: The name

    private var title: some View {
        HStack(alignment: .top, spacing: 4) {
            if let album = current {
                VStack(alignment: .leading, spacing: 3) {
                    Text(album.title).type(.display).foregroundStyle(palette.ink).lineLimit(environment.dynamicTypeSize.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                    Text(album.artist).type(.body).foregroundStyle(palette.quiet)
                }
                .id("\(album.id) \(album.title)").transition(.blurFade)
                Spacer(minLength: 8)
                if let more { IconButton(icon: .more, name: "More for \(album.title)", isDim: true, action: more).padding(.top, 9) }
                PlayButton(isPlaying: isTaken && isPlaying, name: isTaken && isPlaying ? "Pause" : "Play \(album.title)", size: 60) {
                    isTaken ? toggle() : play(album)
                }
                .padding(.top, 1)
            }
        }
        .padding(.horizontal, StageLayout.margin)
    }

    // MARK: Touch

    private var touch: some View {
        Color.clear.contentShape(.rect).frame(height: layout.titleTop)
            .onRecordPan(canPullDown: { scroll <= 1 }, changed: drag, ended: release)
            .simultaneousGesture(SpatialTapGesture().onEnded { touch in TouchTrail.shared.tap { tap(touch.location) } })
            .accessibilityElement()
            .accessibilityLabel(current.map { "\($0.title) by \($0.artist)" } ?? "")
            .accessibilityValue("Record \(facing + 1) of \(albums.count)\(isTaken ? ", on the deck" : "")")
            .accessibilityAdjustableAction { turn(to: facing + ($0 == .increment ? 1 : -1)) }
            .accessibilityAction(named: "Play") { playFacing() }
    }

    private var spacing: CGFloat { layout.shelfRadius * 1.05 }

    private func drag(_ value: RecordDrag) {
        let pulling = isPulling ?? (value.moved.height > abs(value.moved.width))
        isPulling = pulling
        if pulling {
            // It comes easily at first and then resists, so letting go feels like a decision.
            if !isTaken { pull = max(value.moved.height, 0) * 0.8 }
        } else {
            let from = start ?? position
            start = from
            position = min(max(from - value.moved.width / spacing, -0.35), Double(albums.count) - 0.65)
            face(Int(position.rounded()))
        }
    }

    private func release(_ value: RecordDrag) {
        defer { (start, isPulling) = (nil, nil) }
        if isPulling == true {
            if value.predicted.height > 130 { playFacing() } else { withAnimation(environment.motion(Motion.settle)) { pull = 0 } }
        } else if let start {
            turn(to: Int((start - value.predicted.width / spacing).rounded()))
        }
    }

    private func tap(_ point: CGPoint) {
        let away = point.x - layout.facing.x
        guard abs(away) > layout.shelfRadius else { return }
        turn(to: facing + (away < 0 ? -1 : 1))
    }

    private func turn(to index: Int) {
        let goal = min(max(index, 0), albums.count - 1)
        withAnimation(environment.motion(Motion.settle)) { position = Double(goal) }
        face(goal)
    }

    private func face(_ index: Int) {
        let index = min(max(index, 0), albums.count - 1)
        guard index != facing else { return }
        facing = index
        haptics?.pass()
    }

    private func playFacing() {
        if let current { play(current) }
    }
}

/// Pages go out of the light before they reach the words at the top or the rim at the bottom.
struct PageFade: View {
    var layout: StageLayout
    var bottomSpace: CGFloat

    var body: some View {
        let height = layout.size.height
        LinearGradient(stops: [.init(color: .clear, location: (layout.top + 32) / height), .init(color: .black, location: (layout.top + 62) / height),
                               .init(color: .black, location: 1 - (bottomSpace + 24) / height), .init(color: .clear, location: 1 - (bottomSpace - 26) / height)],
                       startPoint: .top, endPoint: .bottom)
    }
}
