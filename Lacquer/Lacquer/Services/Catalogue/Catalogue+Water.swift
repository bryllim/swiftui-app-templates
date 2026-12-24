import Bandroom

extension Catalogue {
    static let lowWater: Album = {
        let band = Band(album: "low-water", lead: .tines, chords: .felt, feel: .held)
        return Album(
            id: band.album, title: "Low Water", artist: "Ines Halloran Trio", year: 2019,
            notes: "Recorded over two evenings in a boathouse, with the doors open for the first one and shut for the second.",
            pressing: .cobalt, label: LabelDesign(motif: .tide, paper: .white),
            sideA: [
                band.track(1, "Harbour lights", key: Key(10, .major), tempo: 69, swing: 0.16,
                           head: "Bbmaj9 | Gm9 | Ebmaj9 | F9sus | Dm7 | Gm9 | Cm9 F13 | Bbmaj9",
                           bridge: "Ebmaj9 | Dm7 | Cm9 | Bbmaj9 | Ebmaj9 | D7b9 | Gm9 C9 | Cm9 F7b9",
                           motif: "5:1.5 6:.5 5:1 3:1 | 2:3 -:1", answer: "1':1 7:.5 6:.5 5:2 | 3:1 4:.5 3:.5 2:1.5 -:.5"),
                band.track(2, "Slack tide", key: Key(5, .major), tempo: 88, beats: 3,
                           head: "Fmaj9 | Dm9 | Gm9 | C13 | Am7 | Dm9 | Gm9 | C9sus",
                           bridge: "Bbmaj9 | Am7 | Gm9 | Fmaj9 | Bbmaj9 | A7b13 | Dm9 | C9sus",
                           motif: "3:2 5:1 | 6:2.5 -:.5", answer: "1':1.5 7:.5 5:1 | 6:1 5:1 3:1", form: Band.long, feel: .waltz),
                band.track(3, "Nobody on the pier", key: Key(7, .dorian), tempo: 74, swing: 0.2,
                           head: "Gm9 | C9 | Gm9 | C13 | Ebmaj9 | Dm7 | Am7b5 D7b13 | Gm9",
                           bridge: "Cm9 | F13 | Bbmaj9 | Ebmaj9 | Am7b5 | D7b9 | Gm9 | D7b13",
                           motif: "1':.5 7:.5 5:1 4:1 5:1 | 3:2 -:2", answer: "4:1 5:.5 7:.5 1':1.5 7:.5 | 5:2.5 -:1.5")
            ],
            sideB: [
                band.track(4, "Low water", key: Key(1, .major), tempo: 62,
                           head: "Dbmaj9 | Bbm9 | Gbmaj9 | Ab9sus | Fm7 | Bbm9 | Ebm9 Ab13 | Dbmaj9",
                           bridge: "Gbmaj9 | Fm7 | Ebm9 | Dbmaj9 | Gbmaj9 | F7b9 | Bbm9 | Ab9sus",
                           motif: "3:2 2:.5 1:.5 2:1 | 5:3 -:1", answer: "6:1.5 5:.5 3:2 | 4:1 3:1 1:1.5 -:.5", form: Band.short, time: Piece.Time.none),
                band.track(5, "The ferry leaves without us", key: Key(3, .major), tempo: 76, swing: 0.14,
                           head: "Ebmaj9 | Cm9 | Fm9 | Bb13 | Gm7 | Cm9 | Fm9 Bb9sus | Ebmaj9",
                           bridge: "Abmaj9 | Gm7 | Fm9 | Ebmaj9 | Abmaj9 | G7b13 | Cm9 F9 | Fm9 Bb13",
                           motif: "5:1 3:.5 2:.5 3:2 | 1:1 2:1 3:1.5 -:.5", answer: "5:.5 6:.5 1':1 7:1 6:1 | 5:3 -:1")
            ])
    }()

    static let twoRivers: Album = {
        let band = Band(album: "two-rivers", lead: .mallet, chords: .nylon, feel: .broken, time: Piece.Time.none)
        return Album(
            id: band.album, title: "Two Rivers", artist: "Vale and Strandberg", year: 2022,
            notes: "One plays the vibraphone, the other a nylon string guitar older than both of them. They met for the first time that morning.",
            pressing: .confluence, label: LabelDesign(motif: .halves, paper: .white),
            sideA: [
                band.track(1, "Source", key: Key(2, .major), tempo: 80,
                           head: "Dadd9 | Bm7 | Gmaj9 | A7sus | Dadd9 | F#m7 | Gmaj9 A7sus | Dadd9",
                           bridge: "Gmaj9 | F#m7 | Em9 | Dadd9 | Gmaj9 | Bm9 | Em9 | A7sus",
                           motif: "3:1 5:1 6:2 | 5:2.5 -:1.5", answer: "1':1.5 7:.5 6:1 5:1 | 3:2 2:1 -:1"),
                band.track(2, "Eddy", key: Key(9, .minor), tempo: 96, beats: 3,
                           head: "Am9 | Fmaj9 | C6/9 | G/B | Am9 | Dm9 | Em7 | Am9",
                           bridge: "Fmaj9 | C/E | Dm9 | Am9 | Fmaj9 | G6 | Em7 | E7b13",
                           motif: "5:1 7:1 1':1 | 7:2 -:1", answer: "3':1.5 2':.5 1':1 | 7:1 5:1.5 -:.5", form: Band.long)
            ],
            sideB: [
                band.track(3, "Where they meet", key: Key(7, .major), tempo: 72,
                           head: "Gmaj9 | Em9 | Cmaj9 | D7sus | Bm7 | Em9 | Am9 D9 | G6/9",
                           bridge: "Cmaj9 | Bm7 | Am9 | Gmaj9 | Cmaj9 | B7b9 | Em9 | D9sus",
                           motif: "5:1.5 3:.5 2:1 3:1 | 6,:2 1:1 -:1", answer: "2:.5 3:.5 5:1 6:2 | 5:1 3:1.5 -:1.5", time: .brushes, hasPad: true),
                band.track(4, "Silt", key: Key(4, .minor), tempo: 66,
                           head: "Em9 | Cmaj9 | G/B | D6 | Em9 | Am9 | Cmaj9 Bm7 | Em9",
                           bridge: "Am9 | Em7 | Cmaj9 | Gmaj9 | Am9 | F#m7b5 | Cmaj9 | B7sus",
                           motif: "1':2 7:1 5:1 | 4:1 5:2 -:1", answer: "3:1 4:1 5:2 | 7:1.5 5:1.5 -:1", form: Band.short, hasPad: true),
                band.track(5, "Estuary", key: Key(0, .lydian), tempo: 78,
                           head: "Cmaj9 | D/C | Cmaj9 | Em7 | Am9 | Em7 | Fmaj9 G6 | Cmaj9",
                           bridge: "Am9 | Bm7 | Cmaj9 | D6 | Am9 | Em7 | Bm7 | G6",
                           motif: "5:1 2':1 1':1 7:1 | 5:3 -:1", answer: "3:.5 4:.5 5:1 7:2 | 6:1 5:2 -:1")
            ])
    }()
}
