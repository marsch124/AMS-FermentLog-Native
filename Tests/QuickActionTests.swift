import XCTest
@testable import AMSFermentLog

/// 6.9: the Home Screen actions pick the right jars.
final class QuickActionTests: XCTestCase {
    private func jar(_ id: String, start: String, lid: String = "Plain lid", fridge: Bool = false, every: Int = 3) -> Batch {
        var b = Batch(); b.id = id; b.name = id; b.startDate = start; b.lidType = lid; b.remindEveryDays = every
        if fridge { b.movedToFridgeDate = "2026-11-20" }
        return b
    }

    func testPicks() {
        var d = AppData()
        d.batches = [jar("plain", start: "2026-11-20"), jar("airlock", start: "2026-11-22", lid: "Airlock"),
                     jar("cold", start: "2026-11-01", fridge: true)]
        XCTAssertEqual(Logic.jarsToBurp(d).map(\.id), ["plain"], "only fermenting jars with the burp alarm on")
        XCTAssertEqual(Logic.jarForTasteTest(d)?.id, "plain", "due 23 Nov, before the airlock jar's 25 Nov")
        d.batches = [jar("cold", start: "2026-11-01", fridge: true)]
        XCTAssertTrue(Logic.jarsToBurp(d).isEmpty)
        XCTAssertNil(Logic.jarForTasteTest(d))
        XCTAssertEqual(Logic.burpActionText([], at: Date()), "No jar has its burp alarm on, so nothing was burped.")
        XCTAssertEqual(QuickAction(type: "com.schabbauer.AMSFermentLog.burp"), .burp)
    }
}
