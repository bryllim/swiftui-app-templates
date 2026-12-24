import Bandroom

extension Catalogue {
    static let smallFires: Album = {
        let band = Band(album: "small-fires", lead: .felt, chords: .felt, feel: .waltz, time: Piece.Time.none)
        return Album(
            id: band.album, title: "Small Fires", artist: "Maren Oduya", year: 2021,
            notes: "Eleven waltzes were written for this record. Five of them behaved.",
            pressing: .oxblood, label: LabelDesign(motif: .embers, paper: .deep),
            sideA: [
                band.track(1, "Kindling", key: Key(2, .minor), tempo: 92, beats: 3,
                           head: "Dm9 | Gm9 | Bbmaj9 | A7sus | Dm9 | Bbmaj9 | Em7b5 | A7b13",
                           bridge: "Fmaj9 | C/E | Gm9 | Dm9 | Bbmaj9 | Am7 | Gm9 | A7sus",
                           motif: "5:1.5 4:.5 3:1 | 5:2 -:1", answer: "1':1 7:1 5:1 | 6:2 5:1", form: Band.long),
                band.track(2, "Match, candle, room", key: Key(0, .minor), tempo: 100, beats: 3,
                           head: "Cm9 | Abmaj9 | Ebmaj9 | Bb/D | Cm9 | Fm9 | Dm7b5 | G7b13",
                           bridge: "Abmaj9 | Gm7 | Fm9 | Ebmaj9 | Abmaj9 | Bb6 | G7sus | G7b9",
                           motif: "3:1 4:1 5:1 | 1':2.5 -:.5", answer: "7:1.5 6:.5 5:1 | 4:1 3:1 -:1", form: Band.long, hasPad: false),
                band.track(3, "What the smoke did", key: Key(7, .minor), tempo: 84, beats: 3,
                           head: "Gm9 | Ebmaj9 | Cm9 | D7sus | Gm9 | Ebmaj9 | Am7b5 | D7b9",
                           bridge: "Bbmaj9 | F/A | Ebmaj9 | Bbmaj9 | Cm9 | Gm7 | Ebmaj9 | D7sus",
                           motif: "1':2 7:1 | 5:1 3:1.5 -:.5", answer: "4:1 5:1 7:1 | 1':1.5 7:.5 5:1", chords: .nylon, time: .brushes)
            ],
            sideB: [
                band.track(4, "Embers for A.", key: Key(8, .major), tempo: 60,
                           head: "Abmaj9 | Fm9 | Dbmaj9 | Eb7sus | Cm7 | Fm9 | Bbm9 Eb9 | Ab6/9",
                           bridge: "Dbmaj9 | Cm7 | Bbm9 | Abmaj9 | Dbmaj9 | C7b13 | Fm9 | Eb9sus",
                           motif: "3:1.5 5:.5 6:2 | 5:1 3:2 -:1", answer: "1':1 7:.5 6:.5 5:1 3:1 | 2:3 -:1", form: Band.short, feel: .held),
                band.track(5, "Leave the door", key: Key(5, .minor), tempo: 90, beats: 3,
                           head: "Fm9 | Dbmaj9 | Abmaj9 | Eb/G | Fm9 | Bbm9 | Dbmaj9 | C7sus",
                           bridge: "Dbmaj9 | Eb6 | Cm7 | Fm9 | Dbmaj9 | Abmaj9 | Gm7b5 | C7b9",
                           motif: "5:1 1':1 7:1 | 5:2.5 -:.5", answer: "4:1.5 3:.5 2:1 | 3:2 -:1", form: Band.long)
            ])
    }()

    static let lamplit: Album = {
        let band = Band(album: "lamplit", lead: .nylon, chords: .tines, feel: .leaning)
        return Album(
            id: band.album, title: "Lamplit", artist: "Teodor Quill", year: 2017,
            notes: "Written on a balcony, mostly between ten at night and the neighbours asking.",
            pressing: .amber, label: LabelDesign(motif: .sun, paper: .white),
            sideA: [
                band.track(1, "Ten past ten", key: Key(9, .major), tempo: 104,
                           head: "Amaj9 | Amaj9 | Bm9 | E13 | C#m7 | F#7b13 | Bm9 E9 | A6/9",
                           bridge: "Dmaj9 | C#m7 | Bm9 | Amaj9 | Dmaj9 | C#7b9 | F#m9 B9 | Bm9 E7b9",
                           motif: "3:1.5 2:.5 1:1 2:1 | 3:1.5 5:1.5 -:1", answer: "6:1.5 5:.5 3:2 | 2:1.5 3:.5 1:1 -:1", form: Band.long),
                band.track(2, "Balcony", key: Key(4, .minor), tempo: 96,
                           head: "Em9 | A13 | Em9 | A9 | Cmaj9 | Bm7 | F#m7b5 B7b9 | Em9",
                           bridge: "Am9 | D13 | Gmaj9 | Cmaj9 | F#m7b5 | B7b13 | Em9 | B7b9",
                           motif: "5:.5 7:.5 1':1.5 7:.5 5:1 | 4:1.5 5:1.5 -:1", answer: "3':1 2':.5 1':.5 7:2 | 5:1.5 4:.5 3:1 -:1", form: Band.long),
                band.track(3, "Low voices", key: Key(2, .major), tempo: 88,
                           head: "Dmaj9 | Bm9 | Em9 | A13 | F#m7 | Bm9 | Em9 A7b9 | D6/9",
                           bridge: "Gmaj9 | F#m7 | Em9 | Dmaj9 | Gm6 | F#m7 | B7b9 | Em9 A13",
                           motif: "5:1 6:.5 5:.5 3:2 | 2:1.5 1:1.5 -:1", answer: "3:.5 5:.5 6:1 1':2 | 7:1 5:2 -:1")
            ],
            sideB: [
                band.track(4, "Paper shade", key: Key(7, .major), tempo: 100,
                           head: "Gmaj9 | Em9 | Am9 | D13 | Bm7 | E7b9 | Am9 D9 | G6/9",
                           bridge: "Cmaj9 | Cm6 | Bm7 | E7b9 | Am9 | F9 | Bm7 E7b13 | Am9 D7b9",
                           motif: "1':1.5 7:.5 5:1 6:1 | 5:1.5 3:1.5 -:1", answer: "2:1 3:.5 5:.5 6:1 5:1 | 3:3 -:1", form: Band.long),
                band.track(5, "The neighbours asking", key: Key(0, .major), tempo: 84,
                           head: "Cmaj9 | Am9 | Dm9 | G13 | Em7 | Am9 | Dm9 G7b9 | C6/9",
                           bridge: "Fmaj9 | Fm6 | Em7 | A7b9 | Dm9 | Bb9 | Em7 A7b13 | Dm9 G13",
                           motif: "3:2 5:.5 3:.5 2:1 | 1:2.5 -:1.5", answer: "6:1 5:.5 6:.5 1':2 | 7:1 6:1 5:1 -:1")
            ])
    }()
}
