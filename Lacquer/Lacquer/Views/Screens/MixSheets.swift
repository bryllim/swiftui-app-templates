import SwiftUI

/// What can be done with one track: play it sooner or later, or put it on a mix.
struct TrackSheet: View {
    var track: Track.ID
    var player: PlayerViewModel
    var mixes: MixesViewModel
    var readiness: Readiness
    var retry: () -> Void
    /// Starts a new mix with this track on it.
    var makeMix: () -> Void
    var onDismissed: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        let entry = player.index[track]
        BottomSheet(title: entry?.track.title ?? "Track", subtitle: entry?.album.title, onDismissed: onDismissed) {
            SheetStates(readiness: readiness, rows: 4, retry: retry) {
                if entry == nil {
                    SheetMessage(mood: .warped, title: "This track is gone", message: "The record it was on has been taken off the shelf. Nothing else has changed.")
                } else { Choices(track: track, player: player, mixes: mixes, makeMix: makeMix) }
            }
        }
    }

    private struct Choices: View {
        var track: Track.ID
        var player: PlayerViewModel
        var mixes: MixesViewModel
        var makeMix: () -> Void
        @Environment(\.palette) private var palette
        @Environment(\.dismissSheet) private var dismiss

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                ActionRow(icon: .play, title: "Play next") { player.addNext(track); dismiss() }
                ActionRow(icon: .queue, title: "Add to the queue") { player.addToQueue(track); dismiss() }
                Text("Add to a mix").type(.heading).foregroundStyle(palette.ink).accessibilityAddTraits(.isHeader).padding(.top, 26).padding(.bottom, 4)
                ForEach(mixes.mixes) { mix in
                    ActionRow(title: mix.title, detail: mix.tracks.contains(track) ? "Already on it" : "\(mix.tracks.count)") { mixes.add(track, to: mix.id); dismiss() }
                }
                ActionRow(icon: .plus, title: "New mix", action: makeMix)
            }
        }
    }
}

/// What can be done with one mix.
struct MixSheet: View {
    var mix: Mix.ID
    var mixes: MixesViewModel
    var readiness: Readiness
    var retry: () -> Void
    var addTracks: () -> Void
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Edit mix", onDismissed: onDismissed) {
            SheetStates(readiness: readiness, rows: 4, retry: retry) {
                if let mix = mixes.mix(mix) { Choices(mix: mix, mixes: mixes, addTracks: addTracks) } else {
                    SheetMessage(mood: .sleeved, title: "This mix has been deleted", message: "The records its tracks came from are still on the shelf.")
                }
            }
        }
    }

    private struct Choices: View {
        var mix: Mix
        var mixes: MixesViewModel
        var addTracks: () -> Void
        @State private var title = ""
        @FocusState private var isNaming: Bool
        @Environment(\.dismissSheet) private var dismiss

        var body: some View {
            let place = mixes.mixes.firstIndex { $0.id == mix.id } ?? 0
            VStack(alignment: .leading, spacing: 0) {
                if mixes.isUnsaved { UnsavedNotice { mixes.save() } }
                NameField(title: $title, prompt: "Name", isFocused: $isNaming) { rename() }
                ActionRow(icon: .plus, title: "Add tracks", action: addTracks)
                if place > 0 { ActionRow(icon: .back, title: "Move left on the shelf") { mixes.shift(mix.id, by: -1) } }
                if place < mixes.mixes.count - 1 { ActionRow(icon: .forward, title: "Move right on the shelf") { mixes.shift(mix.id, by: 1) } }
                ActionRow(icon: .close, title: "Delete this mix") { mixes.delete(mix.id); dismiss() }
            }
            .onAppear { title = mix.title }
            .onChange(of: isNaming) { if !isNaming { rename() } }
            .onDisappear { rename() }
        }

        private func rename() {
            // Deleted while the sheet was closing, or not changed at all.
            guard let known = mixes.mix(mix.id), MixesViewModel.tidy(title) != known.title, !title.isEmpty else { return }
            mixes.rename(mix.id, to: title)
        }
    }
}

struct NameField: View {
    @Binding var title: String
    var prompt: String
    var isFocused: FocusState<Bool>.Binding
    var submit: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        TextField(prompt, text: $title, prompt: Text(prompt).foregroundStyle(palette.quiet))
            .textFieldStyle(.plain).type(.heading).foregroundStyle(palette.ink).tint(palette.ink)
            .focused(isFocused).submitLabel(.done).onSubmit(submit)
            .frame(minHeight: 54)
            .overlay(alignment: .bottom) { Rectangle().fill(palette.quiet).frame(height: 1) }
            .onChange(of: title) { if title.count > Mix.longestTitle { title = String(title.prefix(Mix.longestTitle)) } }
    }
}

/// Chooses what goes on a mix. The record at the top is poured again with every track that is added.
struct PickSheet: View {
    /// The mix being added to. Nil makes a new one.
    var mix: Mix.ID?
    /// Tracks a new mix starts with.
    var first: [Track.ID] = []
    var mixes: MixesViewModel
    var readiness: Readiness
    var retry: () -> Void
    var finish: (Mix.ID) -> Void
    var onDismissed: () -> Void

    /// Stands in for the mix until there is one, so that its colour is poured the same way each time.
    private static let unmade = UUID()

    @State private var title = ""
    @State private var chosen: [Track.ID] = []
    @State private var search = ""
    @FocusState private var isNaming: Bool
    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    private var known: Mix? { mix.flatMap(mixes.mix) }

    var body: some View {
        BottomSheet(title: known.map { "Add to \($0.title)" } ?? "New mix", onDismissed: onDismissed) {
            SheetStates(readiness: readiness, rows: 6, retry: retry) {
                VStack(alignment: .leading, spacing: 0) {
                    pour
                    if mix == nil { NameField(title: $title, prompt: "Name it", isFocused: $isNaming) { isNaming = false }.padding(.bottom, 6) }
                    SearchField(text: $search)
                    tracks
                }
            }
        } footer: { if readiness == .ready { Done(title: button, isReady: !chosen.isEmpty || mix != nil, action: press) } }
        // Not before the mix is known: saving would otherwise empty it.
        .onChange(of: readiness, initial: true) { if readiness == .ready { chosen = known?.tracks ?? first } }
    }

    private struct Done: View {
        var title: String
        var isReady: Bool
        var action: () -> Void
        @Environment(\.dismissSheet) private var dismiss
        var body: some View {
            PrimaryButton(title: title) { action(); dismiss() }.disabled(!isReady).opacity(isReady ? 1 : 0.4)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
        }
    }

    private var button: String {
        let count = "\(chosen.count) \(chosen.count == 1 ? "track" : "tracks")"
        return mix == nil ? chosen.isEmpty ? "Choose a track" : "Press \(count)" : "Save \(count)"
    }

    private func press() {
        if let mix {
            mixes.setTracks(chosen, of: mix)
            finish(mix)
        } else { finish(mixes.make(title, tracks: chosen).id) }
    }

    /// The colour so far.
    private var pour: some View {
        let record = mixes.index.press(Mix(id: known?.id ?? PickSheet.unmade, title: known?.title ?? (title.isEmpty ? "New mix" : title), tracks: chosen, made: Date(timeIntervalSince1970: 0)))
        return HStack(spacing: 18) {
            ZStack {
                RecordDisc(look: RecordLook(record), radius: 46, light: chosen.isEmpty ? 0.35 : 1)
            }
            .frame(width: 92, height: 92)
            VStack(alignment: .leading, spacing: 0) {
                Text(chosen.isEmpty ? "Nothing poured yet" : record.seconds.shortDuration).type(.heading).foregroundStyle(palette.ink)
                Text(chosen.isEmpty ? "Every track adds the colour of its record." : record.artist).type(.label).foregroundStyle(palette.quiet)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.bottom, 12)
    }

    @ViewBuilder private var tracks: some View {
        let words = search.trimmingCharacters(in: .whitespaces)
        let shown = mixes.index.albums.compactMap { album -> (album: Album, tracks: [Track])? in
            let tracks = words.isEmpty || album.title.localizedStandardContains(words) ? album.tracks : album.tracks.filter { $0.title.localizedStandardContains(words) }
            return tracks.isEmpty ? nil : (album, tracks)
        }
        if shown.isEmpty {
            SheetMessage(mood: .turning, title: "Nothing is called that", message: "Search by the name of a track or a record.", action: "Clear the search") { search = "" }.padding(.top, 20)
        }
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(shown, id: \.album.id) { group in
                Text(group.album.title).type(.heading).foregroundStyle(palette.ink).accessibilityAddTraits(.isHeader).padding(.top, 24).padding(.bottom, 2)
                ForEach(group.tracks) { track in
                    ActionRow(title: track.title, detail: track.seconds.clockTime, isChosen: chosen.contains(track.id)) {
                        withAnimation(environment.motion(Motion.fade)) {
                            if let place = chosen.firstIndex(of: track.id) { chosen.remove(at: place) } else { chosen.append(track.id) }
                        }
                    }
                }
            }
        }
    }
}

struct SearchField: View {
    @Binding var text: String
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    private var prompt: String { typeSize.isAccessibilitySize ? "Search" : "Title, maker or track" }

    var body: some View {
        HStack(spacing: 10) {
            IconView(.search, size: 20).foregroundStyle(palette.quiet)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(palette.quiet))
                .textFieldStyle(.plain).type(.body).foregroundStyle(palette.ink).tint(palette.ink).autocorrectionDisabled()
            if !text.isEmpty { IconButton(icon: .close, name: "Clear", size: 18, isDim: true) { text = "" } }
        }
        .frame(minHeight: 52)
        .overlay(alignment: .bottom) { Rectangle().fill(palette.faint).frame(height: 1) }
    }
}

#if DEBUG
#Preview("Track, dark") { PreviewStage("-state loaded -sheet track", scheme: .dark) }
#Preview("Track, light") { PreviewStage("-state loaded -sheet track", scheme: .light) }
#Preview("Mix, dark") { PreviewStage("-screen mixes -state loaded -sheet mix", scheme: .dark) }
#Preview("Mix, light") { PreviewStage("-screen mixes -state loaded -sheet mix", scheme: .light) }
#Preview("New mix, dark") { PreviewStage("-screen mixes -state loaded -sheet newmix", scheme: .dark) }
#Preview("New mix, light") { PreviewStage("-screen mixes -state loaded -sheet newmix", scheme: .light) }
#Preview("New mix loading, dark") { PreviewStage("-screen mixes -state loading -sheet newmix", scheme: .dark) }
#Preview("New mix loading, light") { PreviewStage("-screen mixes -state loading -sheet newmix", scheme: .light) }
#Preview("New mix error, dark") { PreviewStage("-screen mixes -state error -sheet newmix", scheme: .dark) }
#Preview("New mix error, light") { PreviewStage("-screen mixes -state error -sheet newmix", scheme: .light) }
#Preview("Track loading, dark") { PreviewStage("-sheet track -state loading", scheme: .dark) }
#Preview("Track loading, light") { PreviewStage("-sheet track -state loading", scheme: .light) }
#Preview("Track error, dark") { PreviewStage("-sheet track -state error", scheme: .dark) }
#Preview("Track error, light") { PreviewStage("-sheet track -state error", scheme: .light) }
#Preview("Mix loading, dark") { PreviewStage("-screen mixes -sheet mix -state loading", scheme: .dark) }
#Preview("Mix loading, light") { PreviewStage("-screen mixes -sheet mix -state loading", scheme: .light) }
#Preview("Mix error, dark") { PreviewStage("-screen mixes -sheet mix -state error", scheme: .dark) }
#Preview("Mix error, light") { PreviewStage("-screen mixes -sheet mix -state error", scheme: .light) }
#Preview("Mix gone, dark") { PreviewStage("-screen mixes -sheet mix -state empty", scheme: .dark) }
#Preview("Mix gone, light") { PreviewStage("-screen mixes -sheet mix -state empty", scheme: .light) }
#Preview("Pick, dark") { PreviewStage("-screen mixes -state loaded -sheet pick", scheme: .dark) }
#Preview("Pick, light") { PreviewStage("-screen mixes -state loaded -sheet pick", scheme: .light) }
#endif
