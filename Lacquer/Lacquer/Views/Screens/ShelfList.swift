import SwiftUI

/// The same records as a plain list, for when you know what you want.
struct ShelfList: View {
    @Bindable var shelf: ShelfViewModel
    var layout: StageLayout
    var bottomSpace: CGFloat
    var play: (Album) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                SearchField(text: $shelf.search).padding(.bottom, 14)
                ForEach(shelf.found) { album in row(album) }
                if shelf.found.isEmpty {
                    SheetMessage(mood: .turning, title: "Nothing is called that", message: "Search by the name of a record, its maker or a track.", action: "Clear the search") { shelf.search = "" }
                        .padding(.top, 28)
                }
            }
            .padding(.horizontal, StageLayout.margin)
            .padding(.top, layout.top + 62)
            .padding(.bottom, bottomSpace)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .mask { PageFade(layout: layout, bottomSpace: bottomSpace) }
    }

    private func row(_ album: Album) -> some View {
        Button { play(album) } label: {
            HStack(spacing: 16) {
                RecordDisc(look: RecordLook(album), radius: 27, view: .deck)
                    // The list fades at its ends, which cuts it off from the room. This is the room for a record to be seen against.
                    .background { Circle().fill(palette.ground).padding(0.5) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(album.title).type(.heading).foregroundStyle(palette.ink)
                    Text(album.artist).type(.label).foregroundStyle(palette.quiet)
                }
                Spacer(minLength: 0)
                // The largest words need the whole width.
                if !typeSize.isAccessibilitySize { Text(album.seconds.shortDuration).type(.figure).foregroundStyle(palette.quiet) }
            }
            .padding(.vertical, 9).contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(album.title) by \(album.artist)")
        .accessibilityHint("Plays it")
    }
}

#if DEBUG
#Preview("List, dark") { PreviewStage("-screen list -state loaded", scheme: .dark) }
#Preview("List, light") { PreviewStage("-screen list -state loaded", scheme: .light) }
#Preview("Nothing found, dark") { PreviewStage("-screen list -state loaded -search kazoo", scheme: .dark) }
#Preview("Nothing found, light") { PreviewStage("-screen list -state loaded -search kazoo", scheme: .light) }
#Preview("List loading, dark") { PreviewStage("-screen list -state loading", scheme: .dark) }
#Preview("List loading, light") { PreviewStage("-screen list -state loading", scheme: .light) }
#Preview("List empty, dark") { PreviewStage("-screen list -state empty", scheme: .dark) }
#Preview("List empty, light") { PreviewStage("-screen list -state empty", scheme: .light) }
#Preview("List error, dark") { PreviewStage("-screen list -state error", scheme: .dark) }
#Preview("List error, light") { PreviewStage("-screen list -state error", scheme: .light) }
#endif
