import XCTest

/// UI tests: every control is found by its accessibility identifier, never by its words (the owner's rule).
final class AppUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func launch(part: String? = nil, sample: Bool = true, extra: [String] = []) -> XCUIApplication {
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"] + (sample ? ["-sample"] : []) + (part.map { ["-part:\($0)"] } ?? []) + extra
        app.launch()
        return app
    }

    /// Any element with an identifier that starts with a prefix (list items carry their record id).
    func first(_ app: XCUIApplication, prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }
    func count(_ app: XCUIApplication, prefix: String) -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).count
    }

    /// The app opens on its first area: the Home tab on the iPhone, the Jars row of the sidebar on iPad and Mac.
    func testLaunchShowsTheFirstArea() {
        let app = launch()
        let tab = app.descendants(matching: .any)["tab-home"].firstMatch
        let side = app.descendants(matching: .any)["sidebar-jars"].firstMatch
        // 30 s: the first launch on GitHub's shared Mac can take long (6.6's run timed out at 10 s while the other 74 passed).
        XCTAssertTrue(tab.waitForExistence(timeout: 30) || side.waitForExistence(timeout: 2))
    }

    /// 7.8.9: Vegetable on a jar opens the list with a search; typing narrows it, a tap chooses.
    func testVegetableIsPickedFromTheSearchList() {
        let app = launch(part: "jars")
        func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
        XCTAssertTrue(el("jar-row-b_sample_cabbage").waitForExistence(timeout: 30))
        el("jar-row-b_sample_cabbage").tap()
        XCTAssertTrue(el("jar-edit").waitForExistence(timeout: 8))
        el("jar-edit").tap()
        let vegetable = app.buttons["jar-vegetable"]
        XCTAssertTrue(vegetable.waitForExistence(timeout: 8))
        vegetable.tap()
        let search = app.textFields["jar-vegetable-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("beet")
        XCTAssertFalse(app.buttons["jar-vegetable-row-Carrot"].exists)
        let row = app.buttons["jar-vegetable-row-Beetroot"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "vegetable-search"
        shot.lifetime = .keepAlways
        add(shot)
        row.tap()
        XCTAssertTrue(vegetable.waitForExistence(timeout: 5))
        XCTAssertTrue(vegetable.label.contains("Beetroot"), vegetable.label)
    }
}
