import Foundation

/// Pick 7: one picture of the flip book with the words that go over it.
struct FlipBookFrame: Equatable {
    var name: String
    var day: Int?
    /// "Day 3 · Saturday 12 December"
    var caption: String
    /// The picture's own words ("" = none).
    var words: String
}

/// Pick 13: what one jar has on one day.
struct CompareCell: Equatable {
    var photo: String?
    /// Taste words of the day's taste tests, joined.
    var words: String
    var ph: Double?
    var burps: Int
}

/// Pick 13: one row of the side-by-side screen — the same day number for both jars; nil = nothing that day.
struct CompareRow: Equatable, Identifiable {
    var day: Int
    var a: CompareCell?
    var b: CompareCell?
    var id: Int { day }
}

extension Logic {
    /// Every Timeline picture of the jar, oldest first, with its caption and its own words.
    static func flipBookFrames(_ b: Batch, now: Date = Date()) -> [FlipBookFrame] {
        var out: [FlipBookFrame] = []
        for e in timelineEntries(b) where !e.photos.isEmpty {
            let day = dayNumber(of: e.date, start: b.startDate)
            var head: [String] = []
            if let day { head.append("Day \(day)") }
            let wd = Human.weekday(e.date)
            if !e.date.isEmpty { head.append([wd, Human.dayMonth(e.date, now: now)].filter { !$0.isEmpty }.joined(separator: " ")) }
            for name in e.photos where !name.isEmpty {
                out.append(FlipBookFrame(name: name, day: day, caption: head.joined(separator: " \u{00b7} "), words: photoNote(e, name)))
            }
        }
        return out
    }

    /// Rows aligned by day number: every day on which either jar has a picture, taste words, a pH or a burp. Oldest day first.
    static func compareRows(_ a: Batch, _ b: Batch) -> [CompareRow] {
        func cells(_ j: Batch) -> [Int: CompareCell] {
            var m: [Int: CompareCell] = [:]
            for e in timelineEntries(j) {
                guard let d = dayNumber(of: e.date, start: j.startDate) else { continue }
                var c = m[d] ?? CompareCell(photo: nil, words: "", ph: nil, burps: 0)
                if c.photo == nil { c.photo = e.photos.first(where: { !$0.isEmpty }) }
                if e.kind == .taste {
                    let t = e.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { c.words += (c.words.isEmpty ? "" : ", ") + t }
                    if let p = e.ph { c.ph = p }
                } else if e.isBurp { c.burps += 1 }
                m[d] = c
            }
            return m
        }
        let ca = cells(a), cb = cells(b)
        return Set(ca.keys).union(cb.keys).sorted().map { CompareRow(day: $0, a: ca[$0], b: cb[$0]) }
    }

    /// The jar's outcome in a few words for the compare header; "" while it has none.
    static func compareVerdict(_ b: Batch) -> String {
        guard let o = b.outcome, o.recorded else { return "" }
        var s = o.success ? "Worked" : "Did not work"
        if let r = overallRating(b) { s += " \u{00b7} \(String(format: "%.1f", r)) of 5" }
        return s
    }
}
