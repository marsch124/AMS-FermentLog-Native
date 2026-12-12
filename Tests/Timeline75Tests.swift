import XCTest
@testable import AMSFermentLog

/// 7.5: day summary, picture words, weekday / day-month words, photoNotes in the file and on Timeline lines, format 5.
final class Timeline75Tests: XCTestCase {
    private func line(_ kind: TimelineEntry.Kind, burp: Bool = false) -> TimelineLine {
        TimelineLine(entry: TimelineEntry(kind: kind, id: UUID().uuidString, date: "2026-12-12", time: "", text: "", isBurp: burp), showTime: false)
    }

    func testDaySummary() {
        XCTAssertEqual(Logic.daySummary([]), "")
        XCTAssertEqual(Logic.daySummary([line(.did, burp: true), line(.did, burp: true)]), "2 burps")
        XCTAssertEqual(Logic.daySummary([line(.did, burp: true), line(.taste), line(.did), line(.did)]),
                       "1 burp \u{00b7} 1 taste test \u{00b7} 2 steps")
    }

    func testPhotoNoteAndCleaning() {
        var e = TimelineEntry(kind: .did, id: "x", date: "", time: "", text: "", isBurp: false, photos: ["a.jpg"])
        e.photoNotes = ["a.jpg": "  bubbly  "]
        XCTAssertEqual(Logic.photoNote(e, "a.jpg"), "bubbly")
        XCTAssertEqual(Logic.photoNote(e, "b.jpg"), "")
        let cleaned = Logic.cleanedPhotoNotes(["a.jpg": " ok ", "b.jpg": "gone", "c.jpg": "  "], photos: ["a.jpg", "c.jpg"])
        XCTAssertEqual(cleaned, ["a.jpg": "ok"])
    }

    func testHumanDays() {
        XCTAssertEqual(Human.weekday("2026-12-12"), "Saturday")
        XCTAssertEqual(Human.weekday("x"), "")
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        XCTAssertEqual(Human.dayMonth("2026-12-12", now: f.date(from: "2026-12-20")!), "12 December")
        XCTAssertEqual(Human.dayMonth("2026-12-12", now: f.date(from: "2027-02-01")!), "12 December 2026")
    }

    func testPhotoNotesSavedAndOnTimeline() throws {
        var s = Step(date: "2026-12-12", text: "Packed", photos: ["a.jpg"]); s.photoNotes = ["a.jpg": "jar"]
        var c = CheckIn(date: "2026-12-12", time: "", tasteNote: "tangy", photos: ["b.jpg"]); c.photoNotes = ["b.jpg": "colour"]
        XCTAssertEqual(try JSONDecoder().decode(Step.self, from: JSONEncoder().encode(s)).photoNotes, ["a.jpg": "jar"])
        XCTAssertEqual(try JSONDecoder().decode(CheckIn.self, from: JSONEncoder().encode(c)).photoNotes, ["b.jpg": "colour"])
        // Old files without the key.
        let old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as! [String: Any]
        var noKey = old; noKey.removeValue(forKey: "photoNotes")
        XCTAssertEqual(try JSONDecoder().decode(Step.self, from: JSONSerialization.data(withJSONObject: noKey)).photoNotes, [:])
        var b = Batch(); b.steps = [s]; b.checkIns = [c]
        let notes = Logic.timelineEntries(b).map(\.photoNotes)
        XCTAssertTrue(notes.contains(["a.jpg": "jar"])); XCTAssertTrue(notes.contains(["b.jpg": "colour"]))
    }

    func testFormat5() { XCTAssertEqual(AppData.currentFormat, 5) }
}
