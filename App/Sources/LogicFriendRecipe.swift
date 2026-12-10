import Foundation

/// 7.3 — a recipe made from a jar's log, to send to a friend: every step keeps its pictures and the time it took,
/// the ingredients carry their amounts, and taste tests become "While it ferments".
extension Logic {

    /// One number for people: 1200 → "1200", 2.5 → "2.5", 2.0 → "2".
    static func plain(_ d: Double) -> String {
        let r = (d * 10).rounded() / 10
        return r == r.rounded() ? String(Int(r)) : String(r)
    }

    /// "10 min", "1 h", "1 h 10".
    static func minutesText(_ m: Int) -> String {
        if m < 60 { return "\(m) min" }
        let h = m / 60, rest = m % 60
        return rest == 0 ? "\(h) h" : "\(h) h \(rest)"
    }

    /// Reads back what `minutesText` wrote ("10 min", "1 h", "1 h 10"); nil for anything else ("Day 3", "daily").
    static func minutesOf(_ t: String) -> Int? {
        let p = t.split(separator: " ").map(String.init)
        if p.count == 2, p[1] == "min", let m = Int(p[0]) { return m }
        if p.count >= 2, p[1] == "h", let h = Int(p[0]) { return h * 60 + (p.count == 3 ? Int(p[2]) ?? 0 : 0) }
        return nil
    }

    /// "1.5 L jar", "750 ml jar"; "" without a size.
    static func makesText(_ ml: Double?) -> String {
        guard let ml, ml > 0 else { return "" }
        return ml >= 1000 ? "\(plain(ml / 1000)) L jar" : "\(plain(ml)) ml jar"
    }

    /// The salt as people talk about it: % of the vegetables (dry-salted) or of the brine.
    static func saltText(_ b: Batch) -> String {
        let p = saltMethod(b) == .brine ? computeBrinePercent(salt: b.saltGrams, water: b.waterMl) : saltPercentOfVeg(salt: b.saltGrams, veg: b.vegGrams)
        return p.map { "\(plain($0)) %" } ?? ""
    }

    /// The ingredient lines, amount first so the recipe page lines them up: "1200 g Savoy cabbage, shredded".
    static func friendIngredients(_ b: Batch) -> [String] {
        var out: [String] = []
        let veg = b.form.isEmpty ? b.vegetable : "\(b.vegetable), \(b.form.lowercased())"
        if !b.vegetable.isEmpty { out.append(b.vegGrams.map { "\(plain($0)) g \(veg)" } ?? veg) }
        if let s = b.saltGrams, s > 0 {
            let pct = saltText(b)
            out.append("\(plain(s)) g salt" + (pct.isEmpty ? "" : " (\(pct))"))
        }
        if let w = b.waterMl, w > 0 { out.append("\(plain(w)) ml water") }
        for a in b.additions where !a.isEmpty {
            let amt = (b.additionAmounts[a] ?? "").trimmingCharacters(in: .whitespaces)
            out.append(amt.isEmpty ? a : "\(amt) \(a)")
        }
        return out
    }

    /// The jar's "What I did" lines (no burps) as recipe steps, oldest first.
    /// A picture-only line gives its pictures to the step before it (or the next one when it comes first).
    /// Time: the minutes until the next step on the same day (1–180), else "Day N" for steps after the first day.
    static func friendSteps(_ b: Batch) -> [RecipeStep] {
        let did = timelineEntries(b).filter { $0.kind == .did && !$0.isBurp }
        var steps: [(entry: TimelineEntry, step: RecipeStep)] = []
        var waiting: [String] = []
        for e in did {
            let words = e.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if words.isEmpty {
                if steps.isEmpty { waiting += e.photos } else { steps[steps.count - 1].step.photos += e.photos }
                continue
            }
            steps.append((e, RecipeStep(title: words, photos: waiting + e.photos)))
            waiting = []
        }
        for i in steps.indices {
            let e = steps[i].entry
            let day = dayNumber(of: e.date, start: b.startDate) ?? 1
            if i + 1 < steps.count, let a = date(fromDay: e.date, time: e.time), !e.time.isEmpty,
               steps[i + 1].entry.date == e.date, !steps[i + 1].entry.time.isEmpty,
               let z = date(fromDay: e.date, time: steps[i + 1].entry.time) {
                let m = Int(z.timeIntervalSince(a) / 60)
                if (1...180).contains(m) { steps[i].step.time = minutesText(m); continue }
            }
            if day > 1 { steps[i].step.time = "Day \(day)" }
        }
        return steps.map(\.step)
    }

    /// Minutes of hands-on work: the timed steps of the first day.
    static func handsOnMinutes(_ steps: [RecipeStep]) -> Int {
        steps.compactMap { minutesOf($0.time) }.reduce(0, +)
    }

    /// "While it ferments": burps, taste tests with their words and pH, the day it went into the fridge.
    static func friendWhileFermenting(_ b: Batch, now: Date = Date()) -> [String] {
        var out: [String] = []
        let burps = b.steps.filter { $0.kind == "burp" }.compactMap { dayNumber(of: $0.date, start: b.startDate) }
        if let first = burps.min(), let last = burps.max() {
            out.append("\(first == last ? "Day \(first)" : "Days \(first)–\(last)") · burped \(burps.count) time\(burps.count == 1 ? "" : "s")")
        }
        for c in b.checkIns.sorted(by: { ($0.date, $0.time) < ($1.date, $1.time) }) {
            let day = dayNumber(of: c.date, start: b.startDate).map { "Day \($0)" } ?? "Taste"
            var parts = [day]
            let w = c.tasteNote.trimmingCharacters(in: .whitespacesAndNewlines)
            if !w.isEmpty { parts.append("“\(w)”") }
            if let ph = c.ph { parts.append("pH \(plain(ph))") }
            if parts.count > 1 { out.append(parts.joined(separator: " · ")) }
        }
        if !b.movedToFridgeDate.isEmpty, let d = dayNumber(of: b.movedToFridgeDate, start: b.startDate) {
            out.append("Day \(d) · ready, into the fridge")
        }
        return out
    }

    /// A few tips the jar itself can tell: room warmth, the weight, burping, and the jar's own notes.
    static func friendTips(_ b: Batch) -> [String] {
        var out = ["Keep everything under the brine."]
        if let t = b.roomTempC { out.append("Room at \(plain(t)) °C — warmer is faster, cooler is slower.") }
        if !b.weightType.isEmpty, b.weightType != "None" { out.append("Hold it down with a \(b.weightType.lowercased()).") }
        if b.lidType == "Plain lid" { out.append("Burp the jar once or twice a day the first week.") }
        out += RecipeText.lines(b.notes).filter { !$0.hasPrefix("From recipe:") }
        return out
    }

    /// The whole recipe for a friend, made from one jar. Open it in the recipe form to change anything before sending.
    static func friendRecipe(from b: Batch, now: Date = Date()) -> Recipe {
        var r = newRecipe(now: now)
        r.title = b.title
        r.category = "Vegetable ferment"
        r.fromJarID = b.id
        let days = fermentDays(b, now: now)
        r.description = "Made \(Human.day(b.startDate, now: now))" + (b.vegetable.isEmpty ? "." : " — \(b.vegetable.lowercased()), salt and time.")
        var photos: [String] = []
        if let head = headPhoto(b) { photos.append(head) }
        for p in b.photos where !photos.contains(p) { photos.append(p) }
        r.photos = photos
        r.ingredients = friendIngredients(b)
        r.equipment = [b.vesselType, b.weightType == "None" ? "" : b.weightType, b.lidType].filter { !$0.isEmpty }
        r.steps = friendSteps(b)
        let hands = handsOnMinutes(r.steps)
        r.activeTime = hands > 0 ? minutesText(hands) : ""
        if let d = days, d > 0 { r.totalTime = "\(d) day\(d == 1 ? "" : "s")" }
        r.makes = makesText(b.jarSizeMl)
        r.salt = saltText(b)
        r.whileFermenting = friendWhileFermenting(b, now: now)
        r.tips = friendTips(b)
        r.storage = b.movedToFridgeDate.isEmpty ? "" : "Keep it in the fridge once it tastes right."
        return r
    }
}
