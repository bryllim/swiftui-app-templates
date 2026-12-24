import SwiftUI

/// A project with its own stone and how today is going. The same row at home, in Projects and in the garden's list.
struct ProjectRow: View {
    var name: String
    var detail: String?
    var pebble: Pebble
    var mood = StoneMood.awake
    var isLarge = false
    /// On sand a row throws a shadow; on the slate of a sheet it does not.
    var isOnSand = true

    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: isLarge ? 22 : 18) {
            StoneView(pebble: pebble, mood: mood, radius: isLarge ? 21 : 16, hasShadow: true).frame(width: isLarge ? 48 : 38)
            VStack(alignment: .leading, spacing: isLarge ? 0 : 2) {
                Text(name).textStyle(isLarge ? .display : .title).foregroundStyle(palette.text.color)
                if let detail { Text(detail).textStyle(.caption).foregroundStyle(palette.textQuiet.color) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .layOnSand(palette, depth: isOnSand ? 0.7 : 0)
        .padding(.vertical, isLarge ? 13 : 14)
        .contentShape(.rect)
    }
}
