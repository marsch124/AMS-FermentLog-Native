import Foundation

// 7.0 — the gut-health picks (his "1, 2, 3, 7", 29 Nov 2026): live ferments this week, the salt calculator,
// "Is this safe?" with the acid reading, and the day-by-day photo flip. Pure rules, Foundation only.

/// How the salt goes in: dissolved in water (a brine), or rubbed straight into the vegetables (sauerkraut).
enum SaltMethod: String, CaseIterable { case brine, dry }

/// What lies on top of the jar (question 1 of "Is this safe?").
enum SafetyTop: String, CaseIterable { case clear, bubbles, whiteFilm, fuzzy }
/// How it smells (question 2).
enum SafetySmell: String, CaseIterable { case sour, yeasty, rotten }
/// The answer, from good to bad.
enum SafetyLevel: String { case fine, skim, throwOut }

struct SafetyVerdict: Equatable {
    var level: SafetyLevel
    /// Short heading: "All is well", "Kahm yeast: skim it off", "Mould: throw it out".
    var title: String
    /// One sentence each, what to do.
    var lines: [String]
    /// The words of the Timeline line when he keeps the result: "Safety check: …".
    var timelineText: String
}

/// This week's live ferments: Monday to Sunday.
struct WeekOfServings: Equatable {
    /// Seven days, Monday first: true = something live was eaten that day.
    var days: [Bool]
    /// How many of the 7 days had one.
    var daysWith: Int
    /// The different kinds, first spelling kept, in the order first eaten.
    var kinds: [String]
    /// How many servings in all.
    var count: Int
    /// Monday of this week, "2026-11-23".
    var weekStart: String
}

/// One picture of the day-by-day flip: the file, its day number (start day = Day 1) and its caption.
struct FlipFrame: Equatable {
    var name: String
    var day: Int?
    var caption: String
}

extension Logic {

    // MARK: Live ferments this week (1)

    /// Live foods offered beside his own jars in "I had some".
    static let FERMENTED_FOODS = ["Sauerkraut", "Kimchi", "Pickles", "Kefir", "Yoghurt", "Kombucha", "Miso", "Cheese", "Sourdough"]
    /// Tim Spector's aim: a little, every day — so the week's goal is 7 of 7 days.
    static let LIVE_DAYS_GOAL = 7

    /// The choices of "I had some": the jars that are fermenting or in the fridge (by their name), then the common
    /// live foods that are not already there (case blind).
    static func servingChoices(_ batches: [Batch]) -> [String] {
        var out: [String] = []
        var seen = Set<String>()
        func add(_ s: String) {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            let k = t.lowercased()
            guard !t.isEmpty, !seen.contains(k) else { return }
            seen.insert(k); out.append(t)
        }
        for b in batches where !b.isRemoved && batchStatus(b) != .done { add(b.title) }
        for f in FERMENTED_FOODS { add(f) }
        return out
    }

    static func serving(food: String, batchID: String = "", at: Date, loggedBy: String = "") -> Serving {
        var s = Serving()
        s.food = food.trimmingCharacters(in: .whitespacesAndNewlines)
        s.batchID = batchID
        s.date = isoDay(at); s.time = clock(at)
        s.loggedBy = loggedBy
        s.createdAt = at; s.modifiedAt = at
        return s
    }

    /// Monday of the week that holds `now`.
    static func mondayOf(_ now: Date) -> Date {
        var c = Calendar(identifier: .gregorian); c.timeZone = .current; c.firstWeekday = 2; c.minimumDaysInFirstWeek = 4
        let start = c.startOfDay(for: now)
        let weekday = c.component(.weekday, from: start)        // 1 = Sunday … 7 = Saturday
        let back = (weekday + 5) % 7                              // Monday → 0, Sunday → 6
        return c.date(byAdding: .day, value: -back, to: start) ?? start
    }

    /// This week (Monday to Sunday) of live ferments; removed servings are ignored.
    static func week(_ servings: [Serving], now: Date = Date()) -> WeekOfServings {
        let monday = mondayOf(now)
        let days = (0..<7).map { isoDay(Calendar.current.date(byAdding: .day, value: $0, to: monday) ?? monday) }
        let inWeek = servings.filter { !$0.isRemoved && days.contains($0.date) }
            .sorted { ($0.date, $0.time) < ($1.date, $1.time) }
        var kinds: [String] = []
        var seen = Set<String>()
        for s in inWeek {
            let k = s.food.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !k.isEmpty, !seen.contains(k.lowercased()) else { continue }
            seen.insert(k.lowercased()); kinds.append(k)
        }
        let had = days.map { d in inWeek.contains { $0.date == d } }
        return WeekOfServings(days: had, daysWith: had.filter { $0 }.count, kinds: kinds, count: inWeek.count, weekStart: days[0])
    }

    /// This week's servings, newest first (for the list in "I had some").
    static func servingsThisWeek(_ servings: [Serving], now: Date = Date()) -> [Serving] {
        let start = isoDay(mondayOf(now))
        let end = addDaysPublic(start, 6) ?? start
        return servings.filter { !$0.isRemoved && $0.date >= start && $0.date <= end }
            .sorted { ($0.date, $0.time) > ($1.date, $1.time) }
    }

    static func addDaysPublic(_ day: String, _ n: Int) -> String? {
        guard let d = date(fromDay: day), let r = Calendar.current.date(byAdding: .day, value: n, to: d) else { return nil }
        return isoDay(r)
    }

    // MARK: Salt calculator (2)

    /// The strengths offered, in % of salt.
    static let SALT_STRENGTHS: [Double] = [2, 2.5, 3, 3.5]

    /// Grams of salt for a strength. Brine: the same measure as the jar's brine figure (salt ÷ (salt + water)), so
    /// 2 % of 1000 ml water = 20.4 g. Dry-salted: % of the vegetables' weight, so 2 % of 1000 g = 20 g.
    /// One decimal; nil when the weight it needs is missing or 0, or the strength is not between 0 and 100.
    static func saltNeeded(method: SaltMethod, percent: Double, waterMl: Double?, vegGrams: Double?) -> Double? {
        guard percent > 0, percent < 100 else { return nil }
        let grams: Double
        switch method {
        case .brine:
            guard let w = waterMl, w.isFinite, w > 0 else { return nil }
            grams = percent / (100 - percent) * w
        case .dry:
            guard let v = vegGrams, v.isFinite, v > 0 else { return nil }
            grams = percent / 100 * v
        }
        return (grams * 10).rounded() / 10
    }

    /// Salt as % of the vegetables' weight (a dry-salted jar); nil when a figure is missing or the weight is 0.
    static func saltPercentOfVeg(salt: Double?, veg: Double?) -> Double? {
        guard let s = salt, let v = veg, s.isFinite, v.isFinite, s >= 0, v > 0 else { return nil }
        return s / v * 100
    }

    /// Which way of salting a jar looks like: a brine when it has water, else dry-salted.
    static func saltMethod(_ b: Batch) -> SaltMethod { (b.waterMl ?? 0) > 0 ? .brine : .dry }

    // MARK: Is this safe? (3)

    /// At or below this acid reading (pH) harmful germs cannot grow: the jar is acid enough.
    static let PH_SAFE = 4.6

    static func isAcidSafe(_ ph: Double) -> Bool { ph <= PH_SAFE }

    /// The newest taste test that has an acid reading (Timeline order); nil = none taken.
    static func latestPH(_ b: Batch) -> (ph: Double, date: String)? {
        for e in timelineEntries(b).reversed() where e.kind == .taste {
            if let c = b.checkIns.first(where: { $0.id == e.id }), let ph = c.ph { return (ph, c.date) }
        }
        return nil
    }

    /// The acid reading as words: "pH 4.1".
    static func phText(_ ph: Double) -> String { String(format: "pH %.1f", ph) }

    /// The verdict of the three questions. Fuzzy spots or a rotten smell → throw it out; a flat white film → skim it;
    /// else all is well. Vegetables above the brine add one line (unless it goes out anyway).
    static func safetyVerdict(top: SafetyTop, smell: SafetySmell, covered: Bool) -> SafetyVerdict {
        var v: SafetyVerdict
        if top == .fuzzy {
            v = SafetyVerdict(level: .throwOut, title: "Mould: throw it out", lines: [
                "Raised, fuzzy spots in blue, green, black or pink are mould.",
                "Its roots reach into the whole jar, so scooping it off is not enough.",
                "Throw out the contents and wash the jar and weight in hot soapy water.",
            ], timelineText: "Safety check: mould — thrown out")
        } else if smell == .rotten {
            v = SafetyVerdict(level: .throwOut, title: "Rotten smell: throw it out", lines: [
                "A ferment smells sour, sometimes yeasty — never rotten or like rubbish.",
                "Trust your nose: throw out the contents and wash the jar well.",
            ], timelineText: "Safety check: rotten smell — thrown out")
        } else if top == .whiteFilm {
            v = SafetyVerdict(level: .skim, title: "Kahm yeast: skim it off", lines: [
                "A flat, white, wrinkly film is kahm yeast: harmless, but it can dull the taste.",
                "Skim it off with a clean spoon; it may come back, so look again in a day or two.",
                "Less air helps: fill the jar higher, or keep the lid on.",
            ], timelineText: "Safety check: kahm yeast — skimmed off")
        } else {
            let first = top == .bubbles
                ? "Bubbles and cloudy brine are the good bacteria at work."
                : "A clear or cloudy brine with nothing on top is just right."
            v = SafetyVerdict(level: .fine, title: "All is well", lines: [
                first,
                smell == .yeasty ? "A light yeasty smell is common and harmless." : "A clean, sour smell is what you want.",
            ], timelineText: "Safety check: all is well")
        }
        if !covered && v.level != .throwOut {
            v.lines.append("Push the vegetables back under the brine: mould starts on what sticks out into the air.")
            v.timelineText += ", vegetables pushed under"
        }
        return v
    }

    // MARK: Day-by-day flip (7)

    /// Every Timeline picture of the jar, oldest first, with its day number for the slider ("Day 3").
    static func photoFlip(_ b: Batch, now: Date = Date()) -> [FlipFrame] {
        let byID = Dictionary(timelineEntries(b).map { ($0.id, $0.date) }, uniquingKeysWith: { a, _ in a })
        return photoStory(b, now: now).map { p in
            FlipFrame(name: p.name, day: byID[p.entryID].flatMap { dayNumber(of: $0, start: b.startDate) }, caption: p.caption)
        }
    }
}
