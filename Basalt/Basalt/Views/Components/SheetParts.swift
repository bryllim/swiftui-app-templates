import SwiftUI

/// A sheet's one button. It closes the sheet if what it does worked.
struct SheetFooter: View {
    var title: String
    var isReady = true
    var action: () async -> Bool

    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        Button(title) {
            Task { if await action() { dismiss() } }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!isReady)
        .opacity(isReady ? 1 : 0.4)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 14)
    }
}

/// The stone, a sentence and a way forward, in the size a sheet has room for.
struct SheetMessage: View {
    var mood: StoneMood
    var title: String
    var message: String
    var actionTitle: String
    /// `nil` closes the sheet.
    var action: (() async -> Void)?

    @Environment(\.palette) private var palette
    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        VStack(spacing: Metrics.large) {
            StoneView(mood: mood, radius: 40, hasShadow: true).padding(.top, Metrics.small)
            VStack(spacing: 6) {
                Text(title).textStyle(.title).foregroundStyle(palette.text.color).accessibilityAddTraits(.isHeader)
                Text(message).textStyle(.body).foregroundStyle(palette.textQuiet.color)
            }
            .multilineTextAlignment(.center)
            Button(actionTitle) {
                if let action { Task { await action() } } else { dismiss() }
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
    }
}
