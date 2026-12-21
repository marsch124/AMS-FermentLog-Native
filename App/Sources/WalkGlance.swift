import Foundation

/// 7.8.1: the jars figure for AMS Walk Through's Board. One small file, `Documents/Glance/ferment.json`,
/// in Walk Through's iCloud container (contract: Walk Through's `GlanceFile`). iPhone and iPad only.
enum WalkGlance {
    static let container = "iCloud.com.schabbauer.AMSWalkThrough"

    struct File: Codable, Equatable {
        var tile = "ferment"
        var figure: String
        var line: String
        var dots: [Int]
        var needsYou: Bool
        var needsYouFrom: String?
        var details: [String]
        var updated: String
        var day: String
    }

    /// What a jar waits for, most urgent first.
    enum Need: Int { case ready, taste, burp, none }

    /// A jar is ready when its newest taste test says so (the "Ready" word of the Taste sheet).
    static func isReady(_ b: Batch) -> Bool {
        guard let last = b.checkIns.max(by: { ($0.date, $0.time) < ($1.date, $1.time) }) else { return false }
        // The Taste sheet's own word "Ready", as a whole word: not after "not"/"never"/"almost"/"nearly",
        // and not "ready?", "ready in 2 days", "ready soon", "ready tomorrow".
        let note = last.tasteNote.lowercased()
        let pattern = #"(?<![\p{L}'])(?:(not|isn't|never|almost|nearly)\s+)?ready(?![\p{L}'])(\s*\?|\s+(?:in|soon|tomorrow)(?![\p{L}]))?"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return false }
        return re.matches(in: note, range: NSRange(note.startIndex..., in: note)).contains { m in m.range(at: 1).location == NSNotFound && m.range(at: 2).location == NSNotFound }
    }

    /// A burp slot of today has passed and no burp was logged since 3 hours before it.
    static func burpDue(_ b: Batch, settings: AppSettings, now: Date) -> Bool {
        guard Logic.burpAlarmOn(b) else { return false }
        let today = Logic.isoDay(now)
        let passed = [settings.burpMorning, settings.burpEvening].compactMap { Logic.date(fromDay: today, time: $0) }.filter { $0 <= now }
        guard let slot = passed.max() else { return false }
        let last = Logic.lastBurp(b)
        return last.map { $0 < slot.addingTimeInterval(-3 * 3600) } ?? true
    }

    static func need(_ b: Batch, settings: AppSettings, now: Date) -> Need {
        if isReady(b) { return .ready }
        if Logic.isCheckDue(b, today: now) { return .taste }
        if burpDue(b, settings: settings, now: now) { return .burp }
        return .none
    }

    /// The Board figure: "5 jars", the next thing as the line, the jars with a state as details. Nil when the data has no jars at all.
    static func make(_ data: AppData, now: Date = Date()) -> File? {
        let jars = data.liveBatches.filter { Logic.batchStatus($0) == .fermenting }
        let s = data.settings
        let needs = jars.map { ($0, need($0, settings: s, now: now)) }
        let ready = needs.filter { $0.1 == .ready }.count
        let urgent = needs.filter { $0.1 != .none }.count
        let n = jars.count

        let line: String
        if let r = needs.first(where: { $0.1 == .ready }) { line = "\(r.0.title) is ready" }
        else if let t = needs.first(where: { $0.1 == .taste }) { line = "Taste test: \(t.0.title)" }
        else if let b = needs.first(where: { $0.1 == .burp }) { line = "Burp: \(b.0.title)" }
        else if n == 0 { line = "No jar going" }
        else {
            let next = jars.flatMap { Logic.burpSlots(for: $0, settings: s, from: now, days: 2) }.min()
            let tasteDay = jars.compactMap { Logic.nextCheckDue($0) }.min()
            if let next { line = "Next burp \(Logic.clock(next))" }
            else if let tasteDay { line = "Next taste test \(tasteDay)" }
            else { line = "Nothing due" }
        }

        // Burp due depends on the clock: Walk Through lights the tile itself from this time on.
        let today = Logic.isoDay(now)
        let from = jars.flatMap { Logic.burpSlots(for: $0, settings: s, from: now, days: 1) }.filter { Logic.isoDay($0) == today }.min()

        let ordered = needs.sorted { a, b in
            a.1 != b.1 ? a.1.rawValue < b.1.rawValue : (Logic.dayNumber(a.0, now: now) ?? 0) > (Logic.dayNumber(b.0, now: now) ?? 0)
        }
        let details = ordered.prefix(5).map { j, nd -> String in
            let day = Logic.dayNumber(j, now: now).map { " day \($0)" } ?? ""
            let state: String
            switch nd { case .ready: state = ", ready"; case .taste: state = ", taste test due"; case .burp: state = ", burp due"; case .none: state = "" }
            return j.title + day + state
        }

        return File(figure: n == 0 ? "No jars" : "\(n) \(n == 1 ? "jar" : "jars")", line: line, dots: [n, ready], needsYou: urgent > 0,
                    needsYouFrom: from.map { ISO8601DateFormatter().string(from: $0) }, details: details,
                    updated: ISO8601DateFormatter().string(from: now), day: Logic.isoDay(now))
    }

    private static var last: File?
    private static let lock = NSLock()
    private static func remembered() -> File? { lock.lock(); defer { lock.unlock() }; return last }
    private static func remember(_ f: File) { lock.lock(); last = f; lock.unlock() }

    /// Writes the file when the figures changed (iPhone and iPad; quietly nothing without the container).
    /// The written content is remembered only after the write worked, so a failure is tried again next time.
    static func write(_ data: AppData) {
        #if os(iOS)
        guard let f = make(data) else { return }
        if var a = remembered() { a.updated = f.updated; if a == f { return } }   // unchanged figures: not written again
        Task.detached(priority: .utility) {
            guard let root = FileManager.default.url(forUbiquityContainerIdentifier: container),
                  let raw = try? JSONEncoder().encode(f) else { NSLog("WalkGlance: Walk Through container not available"); return }
            let dir = root.appendingPathComponent("Documents/Glance")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            do { try raw.write(to: dir.appendingPathComponent("ferment.json"), options: .atomic); remember(f) }
            catch { NSLog("WalkGlance: write failed \(error)") }
        }
        #endif
    }
}
