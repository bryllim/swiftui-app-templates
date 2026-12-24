import Foundation

extension SampleLibrary {
    /// The parts of letters, and the spaces between them.
    static let typographyTerms: [Card] = [
        Card(front: "Baseline", back: "The line that letters sit on"),
        Card(front: "x-height", back: "The height of the lowercase x, and so of most small letters"),
        Card(front: "Cap height", back: "How far capitals rise above the baseline"),
        Card(front: "Ascender", back: "The part of b, d or h that rises above the x-height"),
        Card(front: "Descender", back: "The part of p, q or y that falls below the baseline"),
        Card(front: "Counter", back: "The space inside a letter, open or closed"),
        Card(front: "Bowl", back: "The curved stroke round a counter, as in b"),
        Card(front: "Stem", back: "The main upright stroke of a letter"),
        Card(front: "Serif", back: "A small stroke that finishes the end of a larger one"),
        Card(front: "Bracket", back: "The curve that joins a serif to its stem"),
        Card(front: "Terminal", back: "The end of a stroke that has no serif"),
        Card(front: "Crossbar", back: "The level stroke in A and H"),
        Card(front: "Spine", back: "The main curve of an S"),
        Card(front: "Ear", back: "The small stroke at the top right of a two-storey g"),
        Card(front: "Loop", back: "The closed lower part of a two-storey g"),
        Card(front: "Shoulder", back: "The curve that springs from the stem of h, m and n"),
        Card(front: "Apex", back: "The point at the top of an A"),
        Card(front: "Tittle", back: "The dot over an i or a j"),
        Card(front: "Kerning", back: "Changing the space between one pair of letters"),
        Card(front: "Tracking", back: "Changing the space evenly along a run of letters"),
        Card(front: "Leading", back: "The distance from one baseline to the next"),
        Card(front: "Ligature", back: "Two or more letters drawn as one, as in fi"),
        Card(front: "Small caps", back: "Capitals drawn about as tall as the lowercase"),
        Card(front: "Em", back: "A width equal to the size of the type"),
        Card(front: "En", back: "Half an em"),
        Card(front: "Point", back: "A unit for type size: 72 of them make an inch"),
        Card(front: "Widow", back: "The last line of a paragraph, alone at the top of a page"),
        Card(front: "Orphan", back: "The first line of a paragraph, alone at the foot of a page"),
        Card(front: "River", back: "White gaps that line up down a block of justified text"),
        Card(front: "Measure", back: "The length of a line of text")
    ]
}
