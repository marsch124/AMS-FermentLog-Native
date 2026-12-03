import XCTest
@testable import AMSFermentLog

/// 7.1: the All keys window.
final class Keys71Tests: XCTestCase {
    func testTheKeyCardsHaveNoKeyOrIdTwice() {
        let lines = AllKeysList.cards.flatMap(\.lines)
        XCTAssertEqual(Set(lines.map(\.id)).count, lines.count)
        XCTAssertEqual(Set(lines.map(\.key)).count, lines.count)
        XCTAssertTrue(lines.contains { $0.title == "Show all keys" && $0.key == "⇧⌘?" })
    }
}
