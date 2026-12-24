import Bandroom

extension Catalogue {
    static let longField: Album = {
        let band = Band(album: "long-field", lead: .felt, chords: .nylon, feel: .broken, time: Piece.Time.none)
        return Album(
            id: band.album, title: "The Long Field", artist: "Tamsin Orrel", year: 2020,
            notes: "Guitar in the kitchen, piano in the front room, and one microphone in the hall between them.",
            pressing: .moss, label: LabelDesign(motif: .furrows, paper: .white),
            sideA: [
                band.track(1, "Gate", key: Key(7, .major), tempo: 84,
                           head: "Gadd9 | Cmaj9 | Gadd9 | D7sus | Em7 | Cmaj9 | Am7 D7sus | Gadd9",
                           bridge: "Cmaj9 | G/B | Am9 | Em7 | Cmaj9 | G/B | Am9 | D7sus",
                           motif: "1:1 2:1 3:1 5:1 | 6:2 5:1 -:1", answer: "1':1.5 7:.5 5:2 | 6:1 5:1 3:1 -:1"),
                band.track(2, "Hedgerow", key: Key(2, .major), tempo: 108, beats: 3,
                           head: "Dadd9 | A/C# | Bm7 | Gmaj9 | Dadd9 | Gmaj9 | Em7 | A7sus",
                           bridge: "Bm7 | F#m7 | Gmaj9 | Dadd9 | Bm7 | Gmaj9 | Em9 | A7sus",
                           motif: "5:1 3:1 2:1 | 1:2 -:1", answer: "3:1 5:1 6:1 | 5:2.5 -:.5", form: Band.long),
                band.track(3, "Ground frost", key: Key(11, .minor), tempo: 70,
                           head: "Bm9 | Gmaj9 | Dadd9 | A6 | Bm9 | Em9 | Gmaj9 A6 | Bm9",
                           bridge: "Gmaj9 | A6 | F#m7 | Bm7 | Em9 | Dadd9 | Gmaj9 | F#7sus",
                           motif: "5:2 4:1 3:1 | 1:1 2:2 -:1", answer: "3:1 5:1 7:1.5 5:.5 | 4:2 -:2", form: Band.short, hasPad: true)
            ],
            sideB: [
                band.track(4, "The long field", key: Key(0, .major), tempo: 76,
                           head: "Cadd9 | G/B | Am7 | Fmaj9 | Cadd9 | Em7 | Fmaj9 G7sus | Cadd9",
                           bridge: "Fmaj9 | C/E | Dm9 | Am7 | Fmaj9 | C/E | Dm9 | G7sus",
                           motif: "3:1.5 4:.5 5:2 | 1':1 7:1 5:1 -:1", answer: "6:1 5:1 3:2 | 2:1 3:1 1:1 -:1", hasPad: true),
                band.track(5, "Home by the road", key: Key(5, .major), tempo: 80,
                           head: "Fadd9 | Bbmaj9 | Fadd9 | C7sus | Dm7 | Bbmaj9 | Gm7 C7sus | Fadd9",
                           bridge: "Bbmaj9 | F/A | Gm9 | Dm7 | Bbmaj9 | F/A | Gm9 | C7sus",
                           motif: "5:1 6:1 5:1 3:1 | 2:2 3:1 -:1", answer: "1':1 6:1 5:2 | 3:1 2:1 1:1.5 -:.5")
            ])
    }()

    static let winterKitchen: Album = {
        let band = Band(album: "winter-kitchen", lead: .felt, chords: .felt, feel: .broken, time: Piece.Time.none, hasPad: false)
        return Album(
            id: band.album, title: "Winter Kitchen", artist: "Anselm Toivola", year: 2015,
            notes: "Solo piano with a blanket over the strings, so as not to wake anyone. You can hear the kettle if you know where it is.",
            pressing: .clear, label: LabelDesign(motif: .frost, paper: .white),
            sideA: [
                band.track(1, "First up", key: Key(5, .major), tempo: 72,
                           head: "Fmaj9 | C/E | Dm9 | Bbmaj9 | Fmaj9 | Am7 | Gm9 C7sus | F6/9",
                           bridge: "Bbmaj9 | Am7 | Gm9 | Fmaj9 | Bbmaj9 | F/A | Gm9 | C7sus",
                           motif: "5:2 6:1 5:1 | 3:3 -:1", answer: "1':1 7:1 5:2 | 6:1.5 5:.5 3:1 -:1"),
                band.track(2, "Kettle", key: Key(10, .major), tempo: 96, beats: 3,
                           head: "Bbmaj9 | F/A | Gm9 | Ebmaj9 | Bbmaj9 | Dm7 | Cm9 | F7sus",
                           bridge: "Ebmaj9 | Dm7 | Cm9 | Bbmaj9 | Ebmaj9 | D7b13 | Gm9 | F7sus",
                           motif: "3:1 5:1 1':1 | 7:2 -:1", answer: "6:1 5:1 3:1 | 2:2.5 -:.5", form: Band.long)
            ],
            sideB: [
                band.track(3, "Snow, then more of it", key: Key(3, .major), tempo: 64,
                           head: "Ebmaj9 | Bb/D | Cm9 | Abmaj9 | Ebmaj9 | Gm7 | Fm9 Bb7sus | Eb6/9",
                           bridge: "Abmaj9 | Eb/G | Fm9 | Cm9 | Abmaj9 | Gm7 | Fm9 | Bb7sus",
                           motif: "1':1.5 7:.5 5:2 | 3:1 5:2 -:1", answer: "6:2 5:1 3:1 | 2:3 -:1", form: Band.short),
                band.track(4, "Bread", key: Key(0, .major), tempo: 90, beats: 3,
                           head: "Cmaj9 | Am9 | Fmaj9 | G7sus | Em7 | Am9 | Dm9 | G7sus",
                           bridge: "Fmaj9 | Em7 | Dm9 | Cmaj9 | Fmaj9 | E7b13 | Am9 | G7sus",
                           motif: "5:1.5 3:.5 2:1 | 3:2 -:1", answer: "1':1 6:1 5:1 | 3:2.5 -:.5", form: Band.long, feel: .waltz)
            ])
    }()
}
