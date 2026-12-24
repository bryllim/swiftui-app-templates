import Bandroom

extension Catalogue {
    static let nightFerry: Album = {
        let band = Band(album: "night-ferry", lead: .mallet, chords: .tines, feel: .held, time: .pulse)
        return Album(
            id: band.album, title: "Night Ferry", artist: "Pell and Arden", year: 2023,
            notes: "Four hours across, no signal, and a vibraphone in the van. The engine is not on the recording, but it is in the tempo.",
            pressing: .smoke, label: LabelDesign(motif: .wake, paper: .charcoal),
            sideA: [
                band.track(1, "Boarding", key: Key(2, .dorian), tempo: 82,
                           head: "Dm9 | Em7 | Fmaj9 | Em7 | Dm9 | G9 | Fmaj9 Em7 | Dm9",
                           bridge: "Bbmaj9 | Am7 | Gm9 | Dm9 | Bbmaj9 | Am7 | Gm9 | A7sus",
                           motif: "1':1 5:.5 7:.5 5:2 | 4:1 5:1.5 -:1.5", answer: "3':1.5 2':.5 1':1 7:1 | 5:3 -:1"),
                band.track(2, "Car deck", key: Key(9, .dorian), tempo: 90,
                           head: "Am9 | D9 | Am9 | D13 | Fmaj9 | G6 | Em7 | Am9",
                           bridge: "Fmaj9 | Em7 | Dm9 | Cmaj9 | Fmaj9 | Em7 | Bm7b5 | E7b13",
                           motif: "5:.5 7:.5 1':1 2':1 1':1 | 7:1.5 5:1.5 -:1", answer: "4:1 5:1 7:1.5 5:.5 | 3:2.5 -:1.5", form: Band.long),
                band.track(3, "Halfway, one light", key: Key(6, .minor), tempo: 66,
                           head: "F#m9 | Dmaj9 | A6/9 | E6 | F#m9 | Bm9 | Dmaj9 C#7sus | F#m9",
                           bridge: "Dmaj9 | E6 | C#m7 | F#m7 | Bm9 | A/C# | Dmaj9 | C#7b13",
                           motif: "5:2 1':1 7:1 | 5:3 -:1", answer: "3':1 2':1 1':2 | 7:1 5:2 -:1", form: Band.short, time: Piece.Time.none)
            ],
            sideB: [
                band.track(4, "Night ferry", key: Key(0, .dorian), tempo: 78, swing: 0.12,
                           head: "Cm9 | F9 | Cm9 | F13 | Abmaj9 | Gm7 | Dm7b5 G7b13 | Cm9",
                           bridge: "Fm9 | Bb13 | Ebmaj9 | Abmaj9 | Dm7b5 | G7b9 | Cm9 | G7b13",
                           motif: "1':1.5 7:.5 5:1 4:1 | 5:2.5 -:1.5", answer: "3':1 1':.5 7:.5 1':2 | 5:1 4:1 3:1 -:1"),
                band.track(5, "Ramp down", key: Key(7, .mixolydian), tempo: 86,
                           head: "G9sus | Fmaj9 | Cmaj9 | G9sus | Em7 | Fmaj9 | Am7 D7sus | G6/9",
                           bridge: "Cmaj9 | Bm7 | Am9 | G6/9 | Fmaj9 | Em7 | Am9 | D7sus",
                           motif: "5:1 1':1 7:.5 5:1.5 | 6:1 5:2 -:1", answer: "2':1 1':1 6:2 | 5:1 3:1.5 -:1.5")
            ])
    }()

    static let weatherInside: Album = {
        let band = Band(album: "weather-inside", lead: .tines, chords: .mallet, feel: .broken, time: Piece.Time.none)
        return Album(
            id: band.album, title: "Weather Inside", artist: "The Lune Committee", year: 2024,
            notes: "Five people, one rule: nobody may play louder than the rain. No two copies are the same colour.",
            pressing: .marbled, label: LabelDesign(motif: .isobars, paper: .white),
            sideA: [
                band.track(1, "Low pressure", key: Key(5, .lydian), tempo: 70,
                           head: "Fmaj9 | G/F | Fmaj9 | Em7 | Dm9 | Am7 | Bm7b5 Cmaj9 | Fmaj9",
                           bridge: "Dm9 | Em7 | Fmaj9 | G6 | Dm9 | Am9 | Em7 | C6/9",
                           motif: "3:2 4:1 5:1 | 7:3 -:1", answer: "1':1 7:1 5:2 | 4:1 5:2 -:1"),
                band.track(2, "Fog in the stairwell", key: Key(1, .minor), tempo: 64,
                           head: "C#m9 | Amaj9 | E6/9 | B6 | C#m9 | F#m9 | Amaj9 B6 | C#m9",
                           bridge: "Amaj9 | B6 | G#m7 | C#m7 | F#m9 | E/G# | Amaj9 | G#7sus",
                           motif: "5:3 4:1 | 3:2 1:1 -:1", answer: "7:1 1':1 7:2 | 5:1.5 4:1.5 -:1", form: Band.short, lead: .felt)
            ],
            sideB: [
                band.track(3, "Brief sun", key: Key(9, .major), tempo: 92,
                           head: "Amaj9 | Dmaj9 | Amaj9 | E9sus | F#m9 | Dmaj9 | Bm9 E9 | A6/9",
                           bridge: "Dmaj9 | C#m7 | Bm9 | Amaj9 | Dmaj9 | C#m7 | Bm9 | E9sus",
                           motif: "5:.5 6:.5 1':1 6:1 5:1 | 3:2.5 -:1.5", answer: "2:1 3:1 5:2 | 6:1 5:1 3:1 -:1", form: Band.long, chords: .nylon, time: .brushes),
                band.track(4, "Isobars", key: Key(4, .dorian), tempo: 100, beats: 3,
                           head: "Em9 | F#m7 | Gmaj9 | F#m7 | Em9 | A9 | Gmaj9 | Em9",
                           bridge: "Cmaj9 | Bm7 | Am9 | Em9 | Cmaj9 | Bm7 | Am9 | B7sus",
                           motif: "1':1 7:1 5:1 | 4:2 -:1", answer: "3:1 5:1 7:1 | 1':2.5 -:.5", form: Band.long),
                band.track(5, "Clearing by evening", key: Key(10, .major), tempo: 66,
                           head: "Bbmaj9 | Dm7 | Ebmaj9 | F7sus | Gm9 | Dm7 | Cm9 F9 | Bb6/9",
                           bridge: "Ebmaj9 | Dm7 | Cm9 | Gm9 | Ebmaj9 | Bb/D | Cm9 | F9sus",
                           motif: "3:1 5:1 1':2 | 7:1 6:1 5:1 -:1", answer: "6:1.5 5:.5 3:2 | 2:1 3:2 -:1")
            ])
    }()
}
