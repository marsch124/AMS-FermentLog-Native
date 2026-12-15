import XCTest
import SwiftUI
@testable import AMSFermentLog

/// 7.7.1: a tab-bar picture is drawn once and kept — a fresh one on every pass can loop the Mac for ever.
@MainActor final class Pictures771Tests: XCTestCase {
    func testTabPicturesAreDrawnOnceAndKept() {
        _ = Mark.image(.jar); _ = Mark.newButtonImage()
        let after = Mark.drawnCount
        for _ in 0..<50 { _ = Mark.image(.jar); _ = Mark.newButtonImage() }
        XCTAssertEqual(Mark.drawnCount, after)
    }
}
