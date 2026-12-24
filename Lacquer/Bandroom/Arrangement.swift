/// Who sits out, and when.
///
/// A piece where everybody plays all the time has no shape, however good the notes are. So every piece has one place where
/// most of the band stops, and one place where it comes back a little stronger. Where that is depends on the seed, and
/// tracks next to each other on an album never do the same thing.
struct Arrangement {
    private enum Plan: Int, CaseIterable {
        /// The bass and brushes wait through the first half of the bridge.
        case openBridge
        /// The second time round starts with only the tune and the chords.
        case bareSecond
        /// The tune comes home over the bass alone.
        case homeAlone
        /// Everything thins out for the two bars before the bridge.
        case heldBreath
        /// The bridge has no tune until its second half.
        case wordless
    }

    private let plan: Plan
    private let lastHead: Int

    init(_ piece: Piece) {
        plan = Plan(rawValue: Int(piece.seed % UInt64(Plan.allCases.count))) ?? .openBridge
        lastHead = max(piece.form.filter { $0 == .head }.count - 1, 0)
    }

    /// How strongly a part plays in a bar, where 1 is as written and nil is not at all.
    func weight(of part: Note.Part, in bar: Bar, isBeforeBridge: Bool) -> Double? {
        let isOpening = bar.place < bar.count / 2, isHome = bar.section == .head && bar.pass == lastHead
        switch plan {
        case .openBridge where bar.section == .bridge:
            return isOpening ? (part == .bass || part == .time ? nil : 0.66) : 1.10
        case .bareSecond where bar.section == .head && bar.pass == 1 && isOpening:
            return part == .melody || part == .chords ? 0.62 : nil
        case .homeAlone where isHome && isOpening:
            return part == .melody || part == .bass ? 0.70 : nil
        case .heldBreath where isBeforeBridge && bar.place >= bar.count - 2:
            return part == .time || part == .bass ? nil : 0.52
        case .wordless where bar.section == .bridge && isOpening:
            return part == .melody || part == .time ? nil : 0.72
        default:
            return isHome ? 1.14 : bar.section == .intro ? 0.80 : 1
        }
    }
}
