import XCTest
@testable import AMSFermentLog

final class AppPicksTests: XCTestCase {
    func testChoicesKeepNoneAndAddYourOwn() {
        let items = AppPicks.choices(["Sticks", "Slices"], allowNone: true)
        XCTAssertEqual(items.map(\.name), ["None", "Sticks", "Slices", "Add your own…"])
        XCTAssertTrue(items[0].pinned)
        XCTAssertEqual(items.last?.id, JarChoicePicker.addOwn)
        XCTAssertEqual(AppPicks.choices(["Carrot"], allowNone: false).first?.name, "Carrot")
    }

    func testARemovedRecipeStaysOnTheList() {
        let items = AppPicks.recipes([], chosen: "r_gone", chosenTitle: "Rye")
        XCTAssertEqual(items.map(\.id), ["", "r_gone"])
        XCTAssertEqual(items.last?.name, "Rye")
        XCTAssertEqual(AppPicks.recipes([], chosen: "").count, 1)
    }
}
