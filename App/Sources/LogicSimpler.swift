import Foundation

/// 7.4 "simpler": the rules behind fewer buttons and shorter pages.
extension Logic {
    /// The kind of ferment a jar is, for the ready-made steps in the Step sheet.
    enum FermentKind: String, CaseIterable, Identifiable {
        case kimchi, sauerkraut, pickles, other
        var id: String { rawValue }
        var title: String {
            switch self {
            case .kimchi: "Kimchi"
            case .sauerkraut: "Sauerkraut"
            case .pickles: "Pickles"
            case .other: "Other"
            }
        }
    }

    /// Guessed from the jar's name, notes, spices, vegetable and water.
    static func guessKind(_ b: Batch) -> FermentKind {
        let words = (b.name + " " + b.notes).lowercased()
        if words.contains("kimchi") || b.additions.contains(where: { ["gochugaru", "fish sauce"].contains($0.lowercased()) }) { return .kimchi }
        if words.contains("kraut") || b.vegetable == "Cabbage" { return .sauerkraut }
        if (b.waterMl ?? 0) > 0 { return .pickles }
        return .other
    }

    /// The ready-made steps of a kind, in the order you make it.
    static func steps(for kind: FermentKind) -> [String] {
        switch kind {
        case .kimchi: ["Salt the leaves", "Rest 2 h", "Rinse 3 times", "Made the paste", "Mixed in the paste", "Packed the jar"]
        case .sauerkraut: ["Cut", "Weighed", "Salted", "Massaged", "Packed", "Weighed down"]
        case .pickles: ["Cut", "Made the brine", "Packed the jar", "Poured in the brine", "Weighed down", "Closed the lid"]
        case .other: ["Weighed", "Cut", "Salted", "Packed the jar", "Weighed down", "Closed the lid"]
        }
    }

    /// Every built-in step of every kind (and the 7.3 list), so "your own steps" never repeats one.
    static var allBuiltInSteps: Set<String> {
        Set(FermentKind.allCases.flatMap { steps(for: $0) } + QUICK_STEPS)
    }

    // MARK: Taste words

    static let TASTE_WORDS = ["Salty", "Sour", "Crunchy", "Soft", "Fizzy", "Ready"]

    /// "Salty, crunchy" (+ ". own words"); the words in TASTE_WORDS order, only the first capitalised.
    static func tasteLine(words: Set<String>, own: String) -> String {
        let picked = TASTE_WORDS.filter { words.contains($0) }
        let head = picked.enumerated().map { $0.offset == 0 ? $0.element : $0.element.lowercased() }.joined(separator: ", ")
        let mine = own.trimmingCharacters(in: .whitespacesAndNewlines)
        if head.isEmpty { return mine }
        return mine.isEmpty ? head : "\(head). \(mine)"
    }

    // MARK: Dry-salted

    /// Kimchi, sauerkraut and cabbage are salted by weight, with no water.
    static func looksDrySalted(name: String, vegetable: String) -> Bool {
        let n = name.lowercased()
        return n.contains("kimchi") || n.contains("kraut") || vegetable == "Cabbage"
    }

    // MARK: Facts as one line

    struct FactPart: Equatable {
        var text: String
        var good: Bool = false
    }

    /// The jar's facts as short parts for one line: vegetable · form · weight · salt · room.
    static func factsParts(_ b: Batch) -> [FactPart] {
        var out: [FactPart] = []
        if !b.vegetable.isEmpty { out.append(FactPart(text: b.vegetable)) }
        if !b.form.isEmpty { out.append(FactPart(text: b.form)) }
        if let v = b.vegGrams { out.append(FactPart(text: String(format: "%g g", v))) }
        if let brine = computeBrinePercent(salt: b.saltGrams, water: b.waterMl) {
            out.append(FactPart(text: String(format: "brine %.1f %%", brine), good: isBrineInRange(brine)))
        } else if let dry = saltPercentOfVeg(salt: b.saltGrams, veg: b.vegGrams) {
            out.append(FactPart(text: String(format: "salt %.1f %% of veg", dry), good: isBrineInRange(dry)))
        }
        if let t = b.roomTempC { out.append(FactPart(text: String(format: "%g °C", t))) }
        return out
    }
}
