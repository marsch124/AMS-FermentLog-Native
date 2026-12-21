import XCTest
@testable import AMSFermentLog

/// 7.8.1: the jars figure for Walk Through's Board (invented jars).
final class WalkGlance781Tests: XCTestCase {
    private func jar(_ name: String, start: String, lid: String = "Airlock") -> Batch {
        var b = Batch(); b.id = name; b.name = name; b.startDate = start; b.lidType = lid; b.remindEveryDays = 0; return b
    }

    func testFigureLineAndDetails() throws {
        var d = AppData()
        var kimchi = jar("Kimchi", start: "2026-12-12"); kimchi.checkIns = [CheckIn(date: "2026-12-20", tasteNote: "Sour, ready")]
        var cold = jar("Cold", start: "2026-12-01"); cold.movedToFridgeDate = "2026-12-10"
        d.batches = [jar("Kraut", start: "2026-12-12"), kimchi, cold, jar("Today", start: "2026-12-21")]
        let now = Logic.date(fromDay: "2026-12-21", time: "10:00")!
        let f = try XCTUnwrap(WalkGlance.make(d, now: now))
        XCTAssertEqual(f.figure, "3 jars"); XCTAssertEqual(f.line, "Kimchi is ready")
        XCTAssertEqual(f.dots, [3, 1]); XCTAssertTrue(f.needsYou)
        XCTAssertEqual(f.details, ["Kimchi day 10, ready", "Kraut day 10", "Today day 1"])
        XCTAssertEqual(f.day, "2026-12-21")
    }

    func testQuietDayAndBurpDue() throws {
        var d = AppData(); d.batches = [jar("Kraut", start: "2026-12-12", lid: "Plain lid")]
        let morning = Logic.date(fromDay: "2026-12-21", time: "07:00")!
        var f = try XCTUnwrap(WalkGlance.make(d, now: morning))
        XCTAssertFalse(f.needsYou); XCTAssertEqual(f.line, "Next burp 08:00")
        XCTAssertEqual(f.needsYouFrom, ISO8601DateFormatter().string(from: Logic.date(fromDay: "2026-12-21", time: "08:00")!), "the tile lights from the next burp time")
        f = try XCTUnwrap(WalkGlance.make(d, now: Logic.date(fromDay: "2026-12-21", time: "09:00")!))
        XCTAssertTrue(f.needsYou); XCTAssertEqual(f.line, "Burp: Kraut")
        var notYet = jar("Kraut", start: "2026-12-12"); notYet.checkIns = [CheckIn(date: "2026-12-20", tasteNote: "Sour, not ready yet")]
        XCTAssertFalse(WalkGlance.isReady(notYet));
        for w in ["Sour, ready in 2 days", "Ready?", "ready soon", "Ready tomorrow"] {
            notYet.checkIns = [CheckIn(date: "2026-12-20", tasteNote: w)]; XCTAssertFalse(WalkGlance.isReady(notYet), w)
        }
        notYet.checkIns = [CheckIn(date: "2026-12-20", tasteNote: "Sour, ready. Lovely")]
        XCTAssertTrue(WalkGlance.isReady(notYet))
    }

    func testBareSchemeIsNotAJarLink() {
        XCTAssertNil(WidgetBridge.jarID(from: URL(string: "amsfermentlog://")!))
    }
}
