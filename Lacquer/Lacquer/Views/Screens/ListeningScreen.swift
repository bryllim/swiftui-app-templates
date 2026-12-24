import SwiftUI

/// The last thirty days, as a stack of records to scale.
struct ListeningScreen: View {
    @Bindable var listening: ListeningViewModel
    var layout: StageLayout
    var bottomSpace: CGFloat
    @Binding var scroll: CGFloat
    /// Goes to a record on the shelf.
    var show: (Album) -> Void
    var goToShelf: () -> Void
    var retry: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    var body: some View {
        switch listening.state {
        case .loading: ListeningSkeleton(layout: layout)
        case .empty:
            StateMessage(mood: .finished, title: "Nothing played lately", message: "What you play is stacked here for thirty days. The longer you listen, the higher it gets.",
                         action: "Go to the shelf", layout: layout, scroll: $scroll, perform: goToShelf)
        case .failed(let failure):
            StateMessage(mood: .warped, title: "The stack didn't load", message: "Nothing has been lost. What you played is still on this phone.",
                         action: "Try again", layout: layout, failure: failure, scroll: $scroll, perform: retry)
        case .loaded(let month): stack(month)
        }
    }

    private func stack(_ month: ListeningMonth) -> some View {
        let picked = listening.pickedDisc, height = layout.floor - layout.top - 116, unit = DiscStack.minutes(month.discs, within: height)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DiscStack(discs: month.discs, picked: listening.picked, width: layout.shelfRadius * 1.72, height: height) { listening.pick($0) }
                    .frame(maxWidth: .infinity).frame(height: layout.floor, alignment: .bottom)
                    .padding(.bottom, layout.titleTop - layout.floor)
                VStack(alignment: .leading, spacing: 3) {
                    Text((picked?.seconds ?? month.seconds).shortDuration).type(.display).foregroundStyle(palette.ink).accessibilityAddTraits(.isHeader)
                    Text(picked.map { "\($0.album.title), \($0.plays) \($0.plays == 1 ? "track" : "tracks") played" } ?? "In the last \(ListeningMonth.days) days. Each disc is \(unit < 60 ? "\(unit) minutes" : unit == 60 ? "an hour" : "\(unit / 60) hours").")
                        .type(.body).foregroundStyle(palette.quiet)
                }
                .id(picked?.id).transition(.blurFade)
                VStack(spacing: 0) { ForEach(month.discs) { row($0) } }.padding(.top, 20)
            }
            .padding(.horizontal, StageLayout.margin)
            .padding(.bottom, bottomSpace + 24)
            .background(alignment: .top) {
                Color.clear.frame(height: 0).onGeometryChange(for: CGFloat.self, of: { -$0.frame(in: .named("stack")).minY }) { scroll = $0 }
            }
            .animation(environment.motion(Motion.fade), value: listening.picked)
        }
        .coordinateSpace(.named("stack"))
        .scrollIndicators(.hidden)
        .mask { PageFade(layout: layout, bottomSpace: bottomSpace) }
        .onDisappear { scroll = 0 }
    }

    private func row(_ disc: ListeningMonth.Disc) -> some View {
        Button { show(disc.album) } label: {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 2).fill(LinearGradient(colors: [disc.album.pressing.tint.lit(1), (disc.album.pressing.second ?? disc.album.pressing.tint).lit(0.7)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 26, height: 6).accessibilityHidden(true)
                let words = environment.dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 14))
                words {
                    Text(disc.album.title).type(.body).foregroundStyle(palette.ink).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Text(disc.seconds.shortDuration).type(.figure).foregroundStyle(palette.quiet)
                }
            }
            .padding(.vertical, 6).frame(minHeight: 52).contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityHint("Shows it on the shelf")
        .overlay(alignment: .bottom) { Hairline() }
    }
}

#if DEBUG
#Preview("Listening, dark") { PreviewStage("-screen listening -state loaded", scheme: .dark) }
#Preview("Listening, light") { PreviewStage("-screen listening -state loaded", scheme: .light) }
#Preview("Empty, dark") { PreviewStage("-screen listening -state empty", scheme: .dark) }
#Preview("Empty, light") { PreviewStage("-screen listening -state empty", scheme: .light) }
#Preview("Loading, dark") { PreviewStage("-screen listening -state loading", scheme: .dark) }
#Preview("Loading, light") { PreviewStage("-screen listening -state loading", scheme: .light) }
#Preview("Error, dark") { PreviewStage("-screen listening -state error", scheme: .dark) }
#Preview("Error, light") { PreviewStage("-screen listening -state error", scheme: .light) }
#endif
