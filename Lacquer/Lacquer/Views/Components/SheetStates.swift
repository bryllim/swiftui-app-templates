import SwiftUI

/// Whether what a sheet is about is known yet.
enum Readiness: Equatable, Sendable {
    case loading, failed(LoadFailure), ready

    init<Value>(_ state: LoadState<Value>) {
        self = switch state {
        case .loading: .loading
        case .failed(let failure): .failed(failure)
        case .empty, .loaded: .ready
        }
    }
}

/// What a sheet shows before its contents are there, and when they could not be had.
struct SheetStates<Content: View>: View {
    var readiness: Readiness
    var rows = 4
    var retry: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        switch readiness {
        case .loading: Skeleton { SkeletonRows(count: rows) }
        case .failed(let failure):
            SheetMessage(mood: .warped, title: "The library didn't load", message: "Nothing has been lost. Everything is still on this phone.", action: "Try again", failure: failure, perform: retry)
        case .ready: content
        }
    }
}

/// An empty or failed sheet: the record, a sentence, and one way on.
struct SheetMessage: View {
    var mood: RecordMood
    var title: String
    var message: String
    var action: String?
    var failure: LoadFailure?
    var perform: () -> Void = {}

    @Environment(\.palette) private var palette
    @Environment(\.startOver) private var startOver

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RecordMascot(mood: mood, size: 148).padding(.leading, -8).padding(.bottom, 6)
            Text(title).type(.heading).foregroundStyle(palette.ink).accessibilityAddTraits(.isHeader)
            Text(failure?.message ?? message).type(.body).foregroundStyle(palette.quiet).lineSpacing(3)
            if let action { PrimaryButton(title: action, action: perform).padding(.top, 14) }
            if failure == .damaged { WordButton(title: "Start a new library", action: startOver) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Something could not be written down. Said where the change was made, with a way to try again.
struct UnsavedNotice: View {
    var retry: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("This couldn't be saved, so it will be lost when the app closes.").type(.label).foregroundStyle(palette.ink)
            Spacer(minLength: 0)
            WordButton(title: "Try again", action: retry)
        }
        .padding(.bottom, 8)
    }
}
