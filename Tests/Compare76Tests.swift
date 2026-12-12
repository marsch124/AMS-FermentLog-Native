import XCTest
@testable import AMSFermentLog

/// 7.6: the side-by-side screen lines two jars up by day number.
final class Compare76Tests: XCTestCase {
    func testCompareRowsAlignByDay() {
        var a = Batch(); a.startDate = "2026-12-01"
        a.steps = [Step(date: "2026-12-01", text: "x", photos: ["a1.jpg", "a2.jpg"]), Step(date: "2026-12-02", text: "", kind: "burp")]
        a.checkIns = [CheckIn(date: "2026-12-03", tasteNote: "sour", ph: 4.2)]
        var b = Batch(); b.startDate = "2026-12-02"
        b.checkIns = [CheckIn(date: "2026-12-03", tasteNote: "mild")]
        let rows = Logic.compareRows(a, b)
        XCTAssertEqual(rows.map(\.day), [1, 2, 3])
        XCTAssertEqual(rows[0].a?.photo, "a1.jpg"); XCTAssertNil(rows[0].b)
        XCTAssertEqual(rows[1].a?.burps, 1); XCTAssertEqual(rows[1].b?.words, "mild")   // b's day 2 = 2026-12-03
        XCTAssertEqual(rows[2].a?.words, "sour"); XCTAssertEqual(rows[2].a?.ph, 4.2); XCTAssertNil(rows[2].b)
    }
}
