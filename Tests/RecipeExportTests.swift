import XCTest
@testable import AMSFermentLog

@MainActor
final class RecipeExportTests: XCTestCase {
    private func recipe() -> Recipe {
        var r = Recipe()
        r.title = "Savoy sauerkraut <b>"
        r.description = "Crunchy & sour"
        r.makes = "1.5 L"; r.salt = "2 %"; r.activeTime = "40 min"; r.totalTime = "14 days"
        r.ingredients = ["1200 g Savoy cabbage, shredded", "24 g Sea salt", "Caraway"]
        r.steps = [RecipeStep(title: "Cut the cabbage", detail: "Quarter, core, slice.", time: "10 min"),
                   RecipeStep(title: "Salt and massage", detail: "Squeeze until it drips.", time: "15 min")]
        r.whileFermenting = ["Days 1–7 · burp once a day", "Day 5 · “tangy” · pH 4.1"]
        r.tips = ["Keep everything under the brine."]
        return r
    }
    private let none: (String) -> Data? = { _ in nil }

    func testContent() {
        let h = RecipeExport.html(recipe(), options: FriendOptions(), author: "Martin", photo: none)
        XCTAssertTrue(h.contains("Cut the cabbage")); XCTAssertTrue(h.contains("Salt and massage"))
        XCTAssertTrue(h.contains("class=\"tm\"")); XCTAssertTrue(h.contains("While it ferments"))
        XCTAssertTrue(h.contains("From Martin’s kitchen")); XCTAssertTrue(h.contains("Made with AMS FermentLog"))
        XCTAssertTrue(h.contains("ev t"))
    }
    func testOptionsAndEscaping() {
        let h = RecipeExport.html(recipe(), options: FriendOptions(times: false, tasting: false, name: true), author: nil, photo: none)
        XCTAssertFalse(h.contains("class=\"tm\"")); XCTAssertFalse(h.contains("hands-on")); XCTAssertFalse(h.contains("While it ferments"))
        XCTAssertFalse(h.contains("kitchen"))
        XCTAssertTrue(h.contains("&lt;b&gt;")); XCTAssertFalse(h.contains("sauerkraut <b>"))
        let h2 = RecipeExport.html(recipe(), options: FriendOptions(times: true, tasting: true, name: false), author: "Martin", photo: none)
        XCTAssertFalse(h2.contains("kitchen"))
    }
    func testPDFAndFile() async throws {
        let f = try RecipeExport.webPageFile(recipe(), options: FriendOptions(), author: "Martin", photo: none)
        XCTAssertTrue(f.lastPathComponent.hasSuffix(".html"))
        let pdf = try await RecipeExport.pdfFile(recipe(), options: FriendOptions(), author: "Martin", photo: none)
        let d = try Data(contentsOf: pdf)
        XCTAssertTrue(d.starts(with: Array("%PDF".utf8)))
        try? d.write(to: URL(fileURLWithPath: "/private/tmp/claude-501/s/539177633037/scratchpad/ellen/test.pdf"))
    }
}
