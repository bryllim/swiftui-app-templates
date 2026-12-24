import Foundation

/// A record: two sides, a sleeve note and a colour.
struct Album: Identifiable, Sendable, Hashable {
    typealias ID = String

    var id: ID
    var title: String
    var artist: String
    var year: Int
    var notes: String
    var pressing: Colourway
    var label: LabelDesign
    var sideA: [Track]
    var sideB: [Track]

    var tracks: [Track] { sideA + sideB }
    var seconds: Double { tracks.reduce(0) { $0 + $1.seconds } }

    /// Which side a track is on. Nil if it is not on this record.
    func side(of track: Track.ID) -> Side? {
        if sideA.contains(where: { $0.id == track }) { return .a }
        if sideB.contains(where: { $0.id == track }) { return .b }
        return nil
    }

    func tracks(on side: Side) -> [Track] { side == .a ? sideA : sideB }
}

enum Side: String, Sendable, Hashable, Codable, CaseIterable {
    case a = "A", b = "B"
}

/// What is printed on the paper in the middle.
struct LabelDesign: Sendable, Hashable, Codable {
    /// Each is drawn from a rule, not a picture.
    enum Motif: String, Sendable, Hashable, Codable, CaseIterable { case tide, embers, sun, furrows, wake, frost, halves, isobars, cues }
    /// `deep` is the record's own colour at its darkest, printed in white.
    enum Paper: String, Sendable, Hashable, Codable { case white, charcoal, deep }

    var motif: Motif
    var paper: Paper
}
