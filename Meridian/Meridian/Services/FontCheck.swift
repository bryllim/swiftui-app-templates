import Foundation
import os

/// A missing font falls back to the system's without a word. This says the word.
enum FontCheck {
    static func run() {
        for face in Typeface.allCases where !face.isAvailable {
            Logger(subsystem: "com.bryllim.templates.meridian", category: "fonts")
                .fault("\(face.rawValue, privacy: .public) is not loaded; text is using the system font")
            assertionFailure("\(face.rawValue) is missing from UIAppFonts or the bundle")
        }
    }
}
