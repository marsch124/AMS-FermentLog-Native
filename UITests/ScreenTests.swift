import XCTest

/// Lean screen tests: one short test per main screen (2–3 identifiers), and one flow on the sample "Cabbage jar".
/// Everything is found by accessibility identifier, never by its words.
final class ScreenTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(part: String? = nil, extra: [String] = []) -> XCUIApplication {
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-sample"] + extra + ["-part:\(part ?? "jars")"]
        app.launch()
        return app
    }
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func withPrefix(_ app: XCUIApplication, _ p: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", p))
    }
    private func see(_ app: XCUIApplication, _ ids: String..., file: StaticString = #filePath, line: UInt = #line) {
        for id in ids { XCTAssertTrue(el(app, id).waitForExistence(timeout: 10), "missing \(id)", file: file, line: line) }
    }
    /// Scrolls the page up until the element can be tapped.
    private func reveal(_ app: XCUIApplication, _ e: XCUIElement) {
        var n = 0
        while !e.isHittable && n < 8 { app.swipeUp(); n += 1 }
        XCTAssertTrue(e.isHittable, "\(e.identifier) not reachable")
    }
    /// Opens the sample Cabbage jar from the jars list.
    private func openCabbage() -> XCUIApplication {
        let app = launch()
        let row = el(app, "jar-row-b_sample_cabbage")
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        see(app, "jar-status")
        return app
    }

    func testJarsList() {
        let app = launch()
        see(app, "jars-stats", "jars-start", "jar-row-b_sample_cabbage")
    }
    /// 7.0: Live ferments card → I had some sheet; the jar's Safety block → Is this safe? (three answers → a verdict).
    func testSpectorScreens() {
        let app = launch()
        see(app, "live-card", "live-dots")
        el(app, "live-add").tap()
        see(app, "serving-sheet", "serving-other")
        app.buttons["Cancel"].firstMatch.tap()
        el(app, "jar-row-b_sample_cabbage").tap()
        // 7.4: "Is this safe?" lives in the top-bar menu "jar-more".
        see(app, "jar-more")
        el(app, "jar-more").tap()
        see(app, "jar-had-some")
        let check = el(app, "jar-safety-check")
        XCTAssertTrue(check.waitForExistence(timeout: 8), "missing jar-safety-check"); check.tap()
        see(app, "safety-sheet")
        for id in ["safety-top-film", "safety-smell-sour", "safety-covered-yes"] { el(app, id).tap() }
        see(app, "safety-verdict", "safety-keep")
    }
    func testJarPage() {
        let app = openCabbage()
        see(app, "jar-edit", "jar-more", "jar-facts", "jar-log-burped", "jar-plan-progress")
    }
    func testJarForm() {
        let app = openCabbage()
        el(app, "jar-edit").tap()
        see(app, "jar-name", "cancel", "save")
    }
    func testRecipes() {
        let app = launch(part: "recipes")
        see(app, "recipe-row-r_sample_sauerkraut", "recipes-new")
        el(app, "recipe-row-r_sample_sauerkraut").tap()
        see(app, "recipe-edit", "recipe-start-jar")
    }
    func testBakes() {
        let app = launch(part: "bakes")
        see(app, "bake-row-k_sample_1", "bakes-log", "bakes-insights")
        el(app, "bake-row-k_sample_1").tap()
        see(app, "bake-edit", "bake-duplicate")
    }
    func testInsights() {
        let app = launch(part: "insights")
        see(app, "insights-switch", "insights-total", "insights-success")
    }
    func testSearch() {
        let app = launch(part: "search")
        see(app, "search-field")
        let f = el(app, "search-field"); f.tap(); f.typeText("cab")
        XCTAssertTrue(withPrefix(app, "jar-row-").firstMatch.waitForExistence(timeout: 8) || withPrefix(app, "search-").count > 1)
    }
    /// 6.3 (7.6: the newest picture now sits large on top): the jar's picture opens large, and Done closes it.
    func testPhotoViewer() {
        let app = launch(extra: ["-samplePhoto"])
        let row = el(app, "jar-row-b_sample_cabbage")
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        let head = el(app, "jar-latest-photo"); XCTAssertTrue(head.waitForExistence(timeout: 10)); head.tap()
        see(app, "photo-viewer", "photo-viewer-done")
        el(app, "photo-viewer-done").tap()
        XCTAssertTrue(el(app, "jar-latest-photo").waitForExistence(timeout: 8))
    }
    func testSettings() {
        let app = launch(part: "settings")
        see(app, "settings-screen")
        let g = el(app, "settings-guide"); reveal(app, g)
        see(app, "settings-whats-new")
        // The version line is the last row of the list: scroll to it too. (25 Nov: on GitHub's Mac the scroll stopped with
        // "How it works" just in view and the version row below it not drawn yet — "missing settings-version".)
        let v = el(app, "settings-version"); reveal(app, v)
    }

    /// Burped (Log bar) → one new line; tick a plan step → progress changes; two typed lines → two more lines.
    func testCabbageJarFlow() {
        let app = openCabbage()
        let lines = { self.withPrefix(app, "jar-timeline-line-").count }
        let burp = el(app, "jar-log-burped"); reveal(app, burp)
        let progress = el(app, "jar-plan-progress").label
        let before = lines()
        burp.tap()
        XCTAssertTrue(waitFor { lines() == before + 1 }, "burp line missing")

        let steps = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'jar-plan-' AND NOT identifier == 'jar-plan-progress'"))
        XCTAssertGreaterThanOrEqual(steps.count, 2)
        let step = steps.element(boundBy: 1); reveal(app, step); step.tap()
        XCTAssertTrue(waitFor { self.el(app, "jar-plan-progress").label != progress }, "progress did not change")

        #if os(macOS)
        // 7.4: the old add box under the Timeline stays on the Mac only.
        let afterTick = lines()   // ticking a step writes a line too
        let text = el(app, "jar-timeline-text"); reveal(app, text); text.tap()
        text.typeText("Pressed it down\nAdded a little brine")
        let add = el(app, "jar-timeline-add"); reveal(app, add); add.tap()
        XCTAssertTrue(waitFor { lines() == afterTick + 2 }, "two lines not added (have \(lines()), was \(afterTick))")
        #endif
    }

    private func waitFor(_ timeout: TimeInterval = 6, _ cond: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end { if cond() { return true }; Thread.sleep(forTimeInterval: 0.3) }
        return cond()
    }

    /// 7.2: the real key press Shift-Command-? opens the All keys window on the Mac (the menu key is taken by macOS).
    func testShiftCommandQuestionMarkOpensAllKeys() throws {
        #if os(macOS)
        let app = launch()
        sleep(3)
        app.typeKey("/", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.staticTexts["All keys"].waitForExistence(timeout: 6))
        #else
        throw XCTSkip("Mac only")
        #endif
    }
}
