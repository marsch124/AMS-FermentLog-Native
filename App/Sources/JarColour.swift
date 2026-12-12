import SwiftUI

/// 7.6: every jar has the colour of its kind of ferment — its tile, day bands, dots and flip book use it.
/// Kimchi red, sauerkraut golden, pickles green, other plum. Never teal. Readable by day and by night.
extension Logic.FermentKind {
    var color: Color {
        switch self {
        case .kimchi: Color(light: 0xC8402E, dark: 0xF0705C)
        case .sauerkraut: Color(light: 0xB7860B, dark: 0xE8B83A)
        case .pickles: Color(light: 0x3F8A35, dark: 0x7CC46E)
        case .other: Color(light: 0x8A4A8C, dark: 0xC88BCB)
        }
    }
}

extension Batch {
    /// The jar's kind as chosen in the Step sheet on this device, else guessed from the jar.
    var fermentKind: Logic.FermentKind {
        UserDefaults.standard.string(forKey: "stepKind-\(id)").flatMap(Logic.FermentKind.init(rawValue:)) ?? Logic.guessKind(self)
    }
    /// 7.6: the jar's own colour.
    var color: Color { fermentKind.color }
}

extension Color {
    /// A colour with one value by day and another by night.
    init(light: UInt32, dark: UInt32) {
        func c(_ v: UInt32) -> (Double, Double, Double) { (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255) }
        let l = c(light), d = c(dark)
        #if os(iOS)
        self = Color(UIColor { t in
            let x = t.userInterfaceStyle == .dark ? d : l
            return UIColor(red: x.0, green: x.1, blue: x.2, alpha: 1)
        })
        #else
        self = Color(NSColor(name: nil) { a in
            let x = a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? d : l
            return NSColor(red: x.0, green: x.1, blue: x.2, alpha: 1)
        })
        #endif
    }
}
