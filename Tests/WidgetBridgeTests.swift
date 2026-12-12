import XCTest
@testable import AMSFermentLog

/// 7.7: the Home Screen widget's snapshot and the burps tapped on it.
final class WidgetBridgeTests: XCTestCase {
    private func jar(_ id: String, start: String = "2026-11-20", lid: String = "Plain lid", fridge: Bool = false) -> Batch {
        var b = Batch(); b.id = id; b.name = id; b.startDate = start; b.lidType = lid
        if fridge { b.movedToFridgeDate = "2026-11-25" }
        return b
    }

    func testSnapshotOnlyFermentingJarsMostDueFirst() {
        var d = AppData()
        d.batches = [jar("airlock", lid: "Airlock"), jar("plain"), jar("cold", fridge: true)]
        let now = Logic.date(fromDay: "2026-12-01", time: "10:00")!
        let s = WidgetSnapshot.build(from: d, now: now)
        XCTAssertEqual(s.jars.map(\.id), ["plain", "airlock"], "no fridge jar; the jar with a burp alarm is due before the one without")
        XCTAssertEqual(s.jars[0].nextBurp(now: now), Logic.date(fromDay: "2026-12-01", time: "20:00"))
        XCTAssertEqual(s.jars[0].dayNumber(now: now), 12)
        XCTAssertNil(s.jars[1].nextBurp(now: now))
    }

    func testAfterBurpSkipsTheNextSlotWithinThreeHours() {
        let now = Logic.date(fromDay: "2026-12-01", time: "19:00")!
        let j = WidgetJar(id: "a", name: "a", kind: "other", startDate: "2026-11-20",
                          slots: [Logic.date(fromDay: "2026-12-01", time: "20:00")!, Logic.date(fromDay: "2026-12-02", time: "08:00")!], lastBurp: nil)
        let after = j.afterBurp(at: now)
        XCTAssertEqual(after.nextBurp(now: now), Logic.date(fromDay: "2026-12-02", time: "08:00"))
        XCTAssertEqual(after.lastBurp, now)
    }

    func testPendingBurpsBecomeTimelineLinesOnce() {
        var d = AppData(); d.batches = [jar("a")]
        let t = Logic.date(fromDay: "2026-12-01", time: "09:10")!
        let out = Store.applyPendingBurps([PendingBurp(jarID: "a", at: t), PendingBurp(jarID: "a", at: t),
                                           PendingBurp(jarID: "gone", at: t)], to: d)
        XCTAssertEqual(out.count, 1)
        XCTAssertEqual(out[0].steps.filter { $0.kind == "burp" }.count, 1, "the same minute twice is written once; a missing jar is skipped")
        XCTAssertEqual(WidgetBridge.jarID(from: WidgetBridge.jarURL("b_1")), "b_1")
    }
}
