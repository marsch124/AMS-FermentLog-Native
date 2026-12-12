import XCTest
@testable import AMSFermentLog

/// 7.6: picture joins a burp, picture words after the camera, activity curve, what happens today, newest first.
final class Jar76Tests: XCTestCase {
    private let now = Logic.date(fromDay: "2026-12-12", time: "16:55")!

    func testPictureJoinsBurpWithinTenMinutes() {
        var b = Batch(); b.startDate = "2026-12-10"
        Logic.burped(&b, at: Logic.date(fromDay: "2026-12-12", time: "16:53")!)
        let n = Logic.addingPicture(to: b, photos: ["p1"], at: now)
        XCTAssertEqual(n.steps.count, 1)
        XCTAssertEqual(n.steps[0].photos, ["p1"])
        let late = Logic.addingPicture(to: b, photos: ["p2"], at: Logic.date(fromDay: "2026-12-12", time: "17:10")!)
        XCTAssertEqual(late.steps.count, 2)
    }

    func testSettingPhotoWords() {
        var b = Batch(); b.steps = [Step(date: "2026-12-12", time: "16:53", text: "Burped the jar", kind: "burp", photos: ["p1"])]
        let n = Logic.settingPhotoWords(b, words: ["p1": "  Lots of bubbles ", "p9": "x"])
        XCTAssertEqual(n.steps[0].photoNotes, ["p1": "Lots of bubbles"])
        XCTAssertEqual(Logic.settingPhotoWords(b, words: ["p1": "  "]), b)
    }

    func testActivityDaysAndWord() {
        var b = Batch(); b.startDate = "2026-12-10"
        b.steps = [Step(date: "2026-12-10", time: "09:00", text: "Burped the jar", kind: "burp"),
                   Step(date: "2026-12-11", time: "09:00", text: "Burped the jar", kind: "burp"),
                   Step(date: "2026-12-11", time: "10:00", text: "Lots of bubbles")]
        let d = Logic.activityDays(b, now: now)
        XCTAssertEqual(d.map(\.score), [1, 3, 0])
        XCTAssertEqual(Logic.activityWord(d), "Settling \u{2014} taste soon")
        XCTAssertEqual(Logic.activityWord(Array(d.prefix(2))), "Rising")
        XCTAssertNil(Logic.activityWord(Array(d.prefix(1))))
    }

    func testWhatHappensAndNewestFirst() {
        XCTAssertEqual(Logic.whatHappens(day: 3, kind: .sauerkraut), "Bubbles are at their busiest \u{2014} burp often.")
        XCTAssertEqual(Logic.whatHappens(day: 2, kind: .kimchi), "Fizzy and tangy already \u{2014} kimchi is quick.")
        func e(_ id: String) -> TimelineLine { TimelineLine(entry: TimelineEntry(kind: .did, id: id, date: "", time: "", text: "", isBurp: false), showTime: false) }
        let days = [TimelineDay(date: "a", day: 1, lines: [e("1"), e("2")]), TimelineDay(date: "b", day: 2, lines: [e("3")])]
        let r = Logic.newestFirst(days)
        XCTAssertEqual(r.map(\.date), ["b", "a"])
        XCTAssertEqual(r[1].lines.map(\.id), ["2", "1"])
    }
}
