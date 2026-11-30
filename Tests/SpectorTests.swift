import XCTest
@testable import AMSFermentLog

/// 7.0: the gut-health rules — salt calculator, "Is this safe?", acid reading, live ferments this week, the day flip, saving.
final class SpectorTests: XCTestCase {
    private func local(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        var c = DateComponents(); c.year = y; c.month = m; c.day = d; c.hour = h; c.minute = 0
        return Calendar.current.date(from: c)!
    }
    private func serving(_ food: String, _ day: String, removed: Bool = false) -> Serving {
        var s = Serving(); s.food = food; s.date = day; s.time = "12:00"
        if removed { s.deletedAt = Date() }
        return s
    }

    func testSaltNeeded() {
        XCTAssertEqual(Logic.saltNeeded(method: .brine, percent: 2, waterMl: 1000, vegGrams: nil), 20.4)
        XCTAssertEqual(Logic.saltNeeded(method: .dry, percent: 2, waterMl: nil, vegGrams: 1000), 20.0)
        XCTAssertEqual(Logic.saltNeeded(method: .dry, percent: 3, waterMl: nil, vegGrams: 750), 22.5)
        XCTAssertNil(Logic.saltNeeded(method: .brine, percent: 2, waterMl: nil, vegGrams: 1000))
        XCTAssertNil(Logic.saltNeeded(method: .dry, percent: 2, waterMl: 1000, vegGrams: nil))
        XCTAssertNil(Logic.saltNeeded(method: .brine, percent: 0, waterMl: 1000, vegGrams: 1000))
    }

    func testBrineResultFeedsBackToTwoPercent() {
        let salt = Logic.saltNeeded(method: .brine, percent: 2, waterMl: 1000, vegGrams: nil)
        XCTAssertEqual(Logic.computeBrinePercent(salt: salt, water: 1000) ?? 0, 2.0, accuracy: 0.05)
    }

    func testSaltPercentOfVeg() {
        XCTAssertEqual(Logic.saltPercentOfVeg(salt: 20, veg: 1000) ?? 0, 2, accuracy: 0.0001)
        XCTAssertNil(Logic.saltPercentOfVeg(salt: 20, veg: 0))
    }

    func testSafetyVerdictLevels() {
        XCTAssertEqual(Logic.safetyVerdict(top: .fuzzy, smell: .sour, covered: true).level, .throwOut)
        XCTAssertEqual(Logic.safetyVerdict(top: .clear, smell: .rotten, covered: true).level, .throwOut)
        XCTAssertEqual(Logic.safetyVerdict(top: .whiteFilm, smell: .sour, covered: true).level, .skim)
        XCTAssertEqual(Logic.safetyVerdict(top: .bubbles, smell: .yeasty, covered: true).level, .fine)
    }

    func testSafetyVerdictUncoveredVegetables() {
        let v = Logic.safetyVerdict(top: .clear, smell: .sour, covered: false)
        XCTAssertEqual(v.level, .fine)
        XCTAssertTrue(v.lines.contains { $0.contains("under the brine") })
        XCTAssertTrue(v.timelineText.hasSuffix(", vegetables pushed under"))
        let bad = Logic.safetyVerdict(top: .fuzzy, smell: .sour, covered: false)
        XCTAssertFalse(bad.lines.contains { $0.contains("under the brine") })
    }

    func testLatestPHSkipsTastesWithoutReading() {
        var b = Batch(); b.startDate = "2026-11-23"
        XCTAssertNil(Logic.latestPH(b)?.ph)
        b.checkIns = [
            CheckIn(date: "2026-11-24", time: "09:00", tasteNote: "a", ph: 4.2),
            CheckIn(date: "2026-11-25", time: "09:00", tasteNote: "b", ph: 3.9),
            CheckIn(date: "2026-11-26", time: "09:00", tasteNote: "c"),          // newest, no reading: skipped
        ]
        let r = Logic.latestPH(b)
        XCTAssertEqual(r?.ph, 3.9); XCTAssertEqual(r?.date, "2026-11-25")
        b.checkIns = [CheckIn(date: "2026-11-26", tasteNote: "c")]
        XCTAssertNil(Logic.latestPH(b))
    }

    func testAcidSafeLine() {
        XCTAssertTrue(Logic.isAcidSafe(4.6))
        XCTAssertFalse(Logic.isAcidSafe(4.7))
    }

    func testWeekOfServings() {
        let now = local(2026, 11, 25)                                   // Wednesday
        let list = [serving("Kefir", "2026-11-23"), serving("kefir", "2026-11-23"), serving("Kimchi", "2026-11-25"),
                    serving("Miso", "2026-11-22"),                       // the Sunday before: outside
                    serving("Cheese", "2026-11-24", removed: true)]      // removed: ignored
        let w = Logic.week(list, now: now)
        XCTAssertEqual(w.weekStart, "2026-11-23")
        XCTAssertEqual(w.daysWith, 2); XCTAssertEqual(w.count, 3)
        XCTAssertEqual(w.days, [true, false, true, false, false, false, false])
        XCTAssertEqual(w.kinds, ["Kefir", "Kimchi"])                    // case blind, first spelling kept
    }

    func testServingChoices() {
        var a = Batch(); a.name = "Carrot sticks"
        var b = Batch(); b.name = "Cabbage"; b.movedToFridgeDate = "2026-11-25"
        var c = Batch(); c.name = "Old radish"; c.outcome = Outcome(); c.outcome?.recorded = true
        var d = Batch(); d.name = "Kimchi"
        let choices = Logic.servingChoices([a, b, c, d])
        XCTAssertEqual(Array(choices.prefix(3)), ["Carrot sticks", "Cabbage", "Kimchi"])
        XCTAssertFalse(choices.contains("Old radish"))
        XCTAssertEqual(choices.filter { $0.lowercased() == "kimchi" }.count, 1)
        XCTAssertTrue(choices.contains("Kefir"))
    }

    func testPhotoFlipDayNumbers() {
        var b = Batch(); b.startDate = "2026-11-23"
        b.steps = [Step(date: "2026-11-23", time: "10:30", text: "Packed", photos: ["a.jpg"])]
        b.checkIns = [CheckIn(date: "2026-11-25", time: "08:12", tasteNote: "tangy", photos: ["c.jpg"])]
        let flip = Logic.photoFlip(b, now: local(2026, 11, 26))
        XCTAssertEqual(flip.map(\.name), ["a.jpg", "c.jpg"])
        XCTAssertEqual(flip.map(\.day), [1, 3])
    }

    func testRoundTripKeepsNewFields() throws {
        var d = AppData()
        var b = Batch(); b.vegGrams = 750
        b.checkIns = [CheckIn(date: "2026-11-25", tasteNote: "ok", ph: 4.1)]
        d.batches = [b]; d.servings = [serving("Kefir", "2026-11-25")]
        let back = try JSONDecoder.app.decode(AppData.self, from: JSONEncoder.app.encode(d))
        XCTAssertEqual(back.servings.map(\.food), ["Kefir"])
        XCTAssertEqual(back.batches.first?.vegGrams, 750)
        XCTAssertEqual(back.batches.first?.checkIns.first?.ph, 4.1)
        XCTAssertEqual(AppData.currentFormat, 3)
    }

    func testOldFileReadsWithoutNewFields() throws {
        let old = #"{"batches":[{"id":"b1","name":"Carrots","checkIns":[{"id":"c1","date":"2026-11-23","tasteNote":"salty"}]}]}"#.data(using: .utf8)!
        let d = try JSONDecoder.app.decode(AppData.self, from: old)
        XCTAssertEqual(d.servings, [])
        XCTAssertNil(d.batches.first?.vegGrams)
        XCTAssertNil(d.batches.first?.checkIns.first?.ph)
    }

    func testMergeKeepsServingsFromBothSides() {
        var a = AppData(); a.servings = [serving("Kefir", "2026-11-23")]
        var b = AppData(); b.servings = [serving("Miso", "2026-11-24")]
        XCTAssertEqual(Set(AppData.merged(a, b).servings.map(\.food)), ["Kefir", "Miso"])
    }
}
