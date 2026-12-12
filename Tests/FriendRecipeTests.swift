import XCTest
@testable import AMSFermentLog

/// 7.3: the recipe made from a jar's log, logging while you make it, the new stored fields.
final class FriendRecipeTests: XCTestCase {
    private func kraut() -> Batch {
        var b = Batch(); b.name = "Savoy sauerkraut"; b.vegetable = "Savoy cabbage"; b.form = "Shredded"
        b.startDate = "2026-12-14"; b.vegGrams = 1200; b.saltGrams = 24; b.waterMl = nil; b.jarSizeMl = 1500; b.roomTempC = 19
        b.additions = ["Caraway", "Juniper"]; b.additionAmounts = ["Caraway": "1 tsp"]
        b.lidType = "Plain lid"; b.weightType = "Glass weight"
        b.steps = [
            Step(date: "2026-12-14", time: "10:00", text: "Cut the cabbage", photos: ["cut.jpg"]),
            Step(date: "2026-12-14", time: "10:04", text: "", photos: ["cut2.jpg"]),           // picture-only → joins "Cut"
            Step(date: "2026-12-14", time: "10:10", text: "Salt and massage"),
            Step(date: "2026-12-14", time: "10:25", text: "Packed the jar", photos: ["pack.jpg"]),
            Step(date: "2026-12-15", time: "08:00", text: "Burped the jar", kind: "burp"),
            Step(date: "2026-12-16", time: "08:00", text: "Burped the jar", kind: "burp"),
            Step(date: "2026-12-16", time: "19:00", text: "Pressed it down"),
        ]
        b.checkIns = [CheckIn(date: "2026-12-18", time: "08:00", tasteNote: "tangy, still crunchy", photos: ["t.jpg"], ph: 4.1)]
        b.movedToFridgeDate = "2026-12-27"
        return b
    }

    func testRecipeFromJar() {
        let r = Logic.friendRecipe(from: kraut(), now: Logic.date(fromDay: "2026-12-28")!)
        XCTAssertEqual(r.ingredients, ["1200 g Savoy cabbage, shredded", "24 g salt (2 %)", "1 tsp Caraway", "Juniper"])
        XCTAssertEqual(r.steps.map(\.title), ["Cut the cabbage", "Salt and massage", "Packed the jar", "Pressed it down"])
        XCTAssertEqual(r.steps[0].photos, ["cut.jpg", "cut2.jpg"])
        XCTAssertEqual(r.steps.map(\.time), ["10 min", "15 min", "", "Day 3"])
        XCTAssertEqual(r.activeTime, "25 min")
        XCTAssertEqual(r.totalTime, "13 days")
        XCTAssertEqual(r.makes, "1.5 L jar")
        XCTAssertEqual(r.salt, "2 %")
        XCTAssertEqual(r.whileFermenting, ["Days 2–3 · burped 2 times", "Day 5 · “tangy, still crunchy” · pH 4.1", "Day 14 · ready, into the fridge"])
        XCTAssertTrue(r.tips.contains("Burp the jar once or twice a day the first week."))
        XCTAssertEqual(r.photos.first, "t.jpg")   // cover = the newest Timeline picture
    }

    func testPictureJoinsRecentStepElseOwnLine() {
        var b = Batch(); b.startDate = "2026-12-14"
        b.steps = [Step(date: "2026-12-14", time: "10:00", text: "Cut")]
        let soon = Logic.date(fromDay: "2026-12-14", time: "10:06")!
        let joined = Logic.addingPicture(to: b, photos: ["p.jpg"], at: soon)
        XCTAssertEqual(joined.steps.count, 1); XCTAssertEqual(joined.steps[0].photos, ["p.jpg"])
        let late = Logic.date(fromDay: "2026-12-14", time: "10:30")!
        let own = Logic.addingPicture(to: b, photos: ["p.jpg"], at: late)
        XCTAssertEqual(own.steps.count, 2); XCTAssertEqual(own.steps[1].text, ""); XCTAssertEqual(own.steps[1].time, "10:30")
    }

    func testRecentOwnStepsAndScreenOn() {
        var b = Batch(); b.startDate = "2026-12-14"
        b.steps = [Step(date: "2026-12-14", time: "10:00", text: "Cut"), Step(date: "2026-12-14", time: "11:00", text: "Made the rice paste")]
        XCTAssertEqual(Logic.recentOwnSteps([b]), ["Made the rice paste"])
        let day1 = Logic.date(fromDay: "2026-12-14", time: "12:00")!
        XCTAssertTrue(Logic.keepsScreenOn(b, switchOn: true, now: day1))
        XCTAssertFalse(Logic.keepsScreenOn(b, switchOn: false, now: day1))
        XCTAssertFalse(Logic.keepsScreenOn(b, switchOn: true, now: Logic.date(fromDay: "2026-12-15")!))
    }

    @MainActor func testNewFieldsSurviveAndCountAsFiles() throws {
        var r = Recipe(); r.tips = ["Keep it under"]; r.whileFermenting = ["Day 5"]; r.makes = "1 L jar"; r.salt = "2 %"
        r.steps = [RecipeStep(title: "Cut", photos: ["s.jpg"])]
        var b = Batch(); b.additionAmounts = ["Garlic": "20 g"]
        var d = AppData(); d.recipes = [r]; d.batches = [b]
        let back = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(d))
        XCTAssertEqual(back.recipes[0], r)
        XCTAssertEqual(back.batches[0].additionAmounts, ["Garlic": "20 g"])
        XCTAssertTrue(Store.photoFiles(in: d).contains("s.jpg"))
        XCTAssertGreaterThanOrEqual(AppData.currentFormat, 4)
    }
}
