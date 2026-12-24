import SwiftUI

/// Which words of a sheet to show. The rest keep their place unseen, so the pile can lay the date and the
/// writing over each other and fade them at different moments.
enum SheetPart { case all, date, writing }

/// The words on a day's sheet.
struct DaySheetWords: View {
    let page: DayPages
    let today: LocalDay
    let timeZone: TimeZone
    /// Room for the words, from one side to the other.
    let width: CGFloat
    /// Today's sheet has more room and larger type.
    var isLarge = false
    /// Its latest page was kept a moment ago.
    var isFresh = false
    var part = SheetPart.all

    @Shades private var shades

    var body: some View {
        VStack(alignment: .leading, spacing: isLarge ? Space.small : 1) {
            HStack(alignment: .center, spacing: Space.small) {
                Text(title).typeset(.caption).foregroundStyle(shades.soft)
                Spacer(minLength: 0)
                if let mood = page.mood {
                    GlassDrop(
                        poise: isFresh ? .kept(MoodBlend(mood)) : GlassDrop.mood(mood), size: isLarge ? 80 : 50,
                        place: MapPoint(x: 0.86, y: 0.4), isLive: false
                    )
                        // The space for the glass's own light is let out over the edges, so the line stays a line.
                        .padding(isLarge ? -17 : -10)
                }
            }
            .opacity(part == .writing ? 0 : 1)
            if let entry = page.entries.first {
                WholeWords(entry.text, isLarge ? .headline : .line, lines: isLarge ? 4 : 2, width: width)
                    .foregroundStyle(shades.strong)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(part == .date ? 0 : 1)
            }
            if isLarge, page.entries.count > 1 {
                Text(page.entries.count == 2 ? "1 more page" : "\(page.entries.count - 1) more pages")
                    .typeset(.caption)
                    .foregroundStyle(shades.soft)
                    .padding(.top, Space.hair)
                    .opacity(part == .date ? 0 : 1)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, Space.margin - Space.gutter + 4)
        .padding(.top, isLarge ? 24 : 16)
    }

    private var title: String {
        var words = DayText.relative(page.day, to: today)
        if let entry = page.entries.first {
            if isLarge { words += ", \(DayText.time(entry))" }
            if let place = DayText.elsewhere(entry, from: timeZone) { words += ", \(place)" }
        }
        return words
    }
}

/// Any other sheet: today's question, a page half-written, or an older page come back.
struct SheetWords: View {
    let title: String
    let words: String
    let style: TypeStyle
    let lines: Int
    let width: CGFloat
    var isSoft = false
    var action: String?
    var part = SheetPart.all
    @Shades private var shades

    var body: some View {
        VStack(alignment: .leading, spacing: action == nil ? 3 : Space.snug) {
            Text(title).typeset(.caption).foregroundStyle(shades.soft).opacity(part == .writing ? 0 : 1)
            WholeWords(words, style, lines: lines, width: width)
                .foregroundStyle(isSoft ? shades.soft : shades.strong)
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(part == .date ? 0 : 1)
            if let action {
                Text(action).typeset(.label).foregroundStyle(shades.strong).frame(minHeight: 44).opacity(part == .date ? 0 : 1)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, Space.margin - Space.gutter + 4)
        .padding(.top, action == nil ? 18 : 26)
    }
}
