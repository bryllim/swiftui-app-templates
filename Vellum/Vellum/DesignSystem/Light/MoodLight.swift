import SwiftUI

/// The colours one mood is lit with. Real skies are never one hue, so each has a neighbour beside it and a
/// little of something warmer or cooler along the horizon.
struct MoodLight: Equatable, Sendable {
    /// The strongest light, low in the field.
    var near: Tone
    /// The same light thinned out by distance.
    var far: Tone
    /// A neighbouring hue on the other side.
    var beside: Tone
    /// The thin band where light meets air.
    var horizon: Tone

    static func light(_ mood: Mood) -> MoodLight {
        switch mood {
        case .bright: MoodLight(near: Tone(0xF0A95C), far: Tone(0xFBE0B8), beside: Tone(0xF3A48E), horizon: Tone(0xFFF1C9))
        case .tender: MoodLight(near: Tone(0xE58FA2), far: Tone(0xF5D3D6), beside: Tone(0xD9A6D6), horizon: Tone(0xFCE3CC))
        case .calm: MoodLight(near: Tone(0x63B3BC), far: Tone(0xC3E3E0), beside: Tone(0x86A9DD), horizon: Tone(0xEEF4DC))
        case .clear: MoodLight(near: Tone(0xA9B8CA), far: Tone(0xDDE4EC), beside: Tone(0xC3C6DC), horizon: Tone(0xF6F1EC))
        case .low: MoodLight(near: Tone(0x7C96CF), far: Tone(0xC9D6EE), beside: Tone(0xA99FD8), horizon: Tone(0xF6DDD3))
        case .restless: MoodLight(near: Tone(0x9A84DB), far: Tone(0xD8CFF3), beside: Tone(0xD78FC0), horizon: Tone(0xDDEBFB))
        }
    }

    /// The same air at night. Picked by eye rather than worked out: dimming amber gives brown, and what the
    /// eye expects after dark is copper.
    static func dark(_ mood: Mood) -> MoodLight {
        switch mood {
        case .bright: MoodLight(near: Tone(0xD07A3E), far: Tone(0x3A1C14), beside: Tone(0x8E3B4C), horizon: Tone(0xFFC58E))
        case .tender: MoodLight(near: Tone(0xBC5A74), far: Tone(0x351722), beside: Tone(0x6C3B80), horizon: Tone(0xF7B3AE))
        case .calm: MoodLight(near: Tone(0x2C8C98), far: Tone(0x0C2A33), beside: Tone(0x2F4F98), horizon: Tone(0x9FE3D8))
        case .clear: MoodLight(near: Tone(0x74859C), far: Tone(0x1B212B), beside: Tone(0x4A4E70), horizon: Tone(0xD8E0EC))
        case .low: MoodLight(near: Tone(0x4767BC), far: Tone(0x131C3A), beside: Tone(0x53469C), horizon: Tone(0xB4C1F5))
        case .restless: MoodLight(near: Tone(0x7552CC), far: Tone(0x211540), beside: Tone(0x913D88), horizon: Tone(0xCBB7FC))
        }
    }

    init(near: Tone, far: Tone, beside: Tone, horizon: Tone) {
        self.near = near
        self.far = far
        self.beside = beside
        self.horizon = horizon
    }

    init(_ blend: MoodBlend, isDark: Bool) {
        func mixed(_ part: KeyPath<MoodLight, Tone>) -> Tone {
            Tone.blend(Mood.allCases.filter { blend[$0] != 0 }.map { mood in
                ((isDark ? Self.dark(mood) : Self.light(mood))[keyPath: part], blend[mood])
            })
        }
        self.init(near: mixed(\.near), far: mixed(\.far), beside: mixed(\.beside), horizon: mixed(\.horizon))
    }
}
