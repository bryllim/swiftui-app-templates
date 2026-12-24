/// The record's moods. It is the app's one character and has no face: it shows how things are by its light, how it stands and how it moves.
enum RecordMood: String, CaseIterable, Sendable, Hashable, Identifiable {
    /// Nothing here: standing half out of a plain sleeve.
    case sleeved
    /// On the deck with the arm beside it.
    case waiting
    /// Turning under the needle, with the lamp full on.
    case playing
    /// Being turned by hand, with the needle up.
    case turning
    /// The arm has gone home and the lamp is fading.
    case finished
    /// Something is wrong: it has gently bent, and its reflection is broken.
    case warped

    var id: String { rawValue }
}
