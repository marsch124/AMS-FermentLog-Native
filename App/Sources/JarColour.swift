import SwiftUI

/// 7.6.1: each kind of ferment has a colour that is used ONLY on a chip with the kind's name ("Kimchi"),
/// so it can never be read as something else. Raspberry, mustard, olive, indigo — hues used nowhere else in the app;
/// white words on them read by day and by night. Never teal.
extension Logic.FermentKind {
    var color: Color {
        switch self {
        case .kimchi: Color(light: 0xC2346E, dark: 0xC2346E)
        case .sauerkraut: Color(light: 0x8F7200, dark: 0x8F7200)
        case .pickles: Color(light: 0x627519, dark: 0x627519)
        case .other: Color(light: 0x4F5FB0, dark: 0x4F5FB0)
        }
    }
}

/// 7.6.1: the kind's name on its own colour — the only place the kind colour appears.
struct KindChip: View {
    let kind: Logic.FermentKind
    var body: some View {
        Text(kind.title).font(.caption.weight(.bold)).foregroundStyle(.white)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(kind.color, in: Capsule())
            .accessibilityIdentifier("kind-chip-\(kind.rawValue)")
    }
}

extension Batch {
    /// The jar's kind as chosen in the Step sheet on this device, else guessed from the jar.
    var fermentKind: Logic.FermentKind {
        UserDefaults.standard.string(forKey: "stepKind-\(id)").flatMap(Logic.FermentKind.init(rawValue:)) ?? Logic.guessKind(self)
    }
    /// 7.6.1: back to the Jars part's orange everywhere (Timeline, Activity, flip book); the kind shows on a KindChip.
    var color: Color { Area.jars.color }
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
