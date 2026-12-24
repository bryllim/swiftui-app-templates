import Foundation
import os

/// A missing font falls back to San Francisco without a word. This says the word.
enum FontCheck {
    static func run() {
        for face in Typeface.allCases where !face.isAvailable {
            Logger(subsystem: "com.bryllim.templates.lumen", category: "fonts")
                .fault("\(face.postScriptName, privacy: .public) is not loaded; text is using the system font")
            assertionFailure("\(face.postScriptName) is missing from UIAppFonts or the bundle")
        }
    }
}
