import Foundation

/// 7.6 — the jar page's activity curve, "what happens in the jar today", and newest day first: rules.
struct ActivityDay: Equatable, Identifiable {
    var day: Int
    var date: String
    /// Burps that day plus 2 for every line that speaks of bubbles, fizz, foam or hissing.
    var score: Int
    var id: Int { day }
}

extension Logic {
    private static let bubbleWords = ["bubbl", "fizz", "foam", "hiss", "active"]

    /// One point per day of the ferment, from Day 1 to its last line (or today while it ferments), at most 30 days.
    static func activityDays(_ b: Batch, now: Date = Date()) -> [ActivityDay] {
        guard let startDay = date(fromDay: b.startDate) else { return [] }
        let entries = timelineEntries(b)
        let lastLine = entries.map(\.date).filter { !$0.isEmpty }.max() ?? b.startDate
        let end = batchStatus(b) == .fermenting ? max(lastLine, isoDay(now)) : lastLine
        guard let total = dayNumber(of: end, start: b.startDate), total >= 1 else { return [] }
        let cal = Calendar(identifier: .gregorian)
        return (1...min(total, 30)).compactMap { n in
            guard let d = cal.date(byAdding: .day, value: n - 1, to: startDay) else { return nil }
            let iso = isoDay(d)
            let day = entries.filter { $0.date == iso }
            let burps = day.filter(\.isBurp).count
            let bubbly = day.filter { e in bubbleWords.contains { e.text.lowercased().contains($0) } }.count
            return ActivityDay(day: n, date: iso, score: burps + 2 * bubbly)
        }
    }

    /// "Rising", "At its peak" or "Settling — taste soon"; nil with fewer than 2 days or no activity at all.
    static func activityWord(_ days: [ActivityDay]) -> String? {
        guard days.count >= 2, let peak = days.map(\.score).max(), peak > 0 else { return nil }
        let last = days[days.count - 1].score, before = days[days.count - 2].score
        if last >= peak && last > before { return "Rising" }
        if last >= peak { return "At its peak" }
        if last > before { return "Rising" }
        return "Settling \u{2014} taste soon"
    }

    /// One short line on what happens in the jar on this day of the ferment, by its kind.
    static func whatHappens(day: Int, kind: FermentKind) -> String {
        switch kind {
        case .kimchi:
            switch day {
            case ...1: return "Salt and chilli draw out the juice."
            case 2...3: return "Fizzy and tangy already \u{2014} kimchi is quick."
            case 4...5: return "A good time to move it to the fridge."
            default: return "Sourer every day; the fridge keeps it as you like it."
            }
        case .pickles:
            switch day {
            case ...2: return "The brine turns cloudy \u{2014} that is normal."
            case 3...5: return "Cucumbers turn from bright to olive green."
            case 6...10: return "Taste: sour and crunchy means ready."
            default: return "Softer from now on; the fridge slows it down."
            }
        case .sauerkraut, .other:
            switch day {
            case ...1: return "Salt pulls water from the vegetables; brine forms."
            case 2...4: return "Bubbles are at their busiest \u{2014} burp often."
            case 5...7: return "Sourness grows and the bubbles slow down."
            case 8...14: return "The flavour deepens; taste every few days."
            default: return "Slow and steady \u{2014} fridge it when you like the taste."
            }
        }
    }

    /// 7.6: the Timeline newest first — today at the top, and the newest line first within a day.
    static func newestFirst(_ days: [TimelineDay]) -> [TimelineDay] {
        days.reversed().map { d in var x = d; x.lines = Array(d.lines.reversed()); return x }
    }
}
