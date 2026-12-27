import XCTest
@testable import AMSFermentLog

/// 7.8.4: the start never waits for iCloud, and nothing is lost meanwhile.
@MainActor
final class SlowStart784Tests: XCTestCase {
    private func tmp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("f784-\(UUID())") }
    private func jar(_ n: String) -> Batch { var b = Batch(); b.id = newID("b"); b.name = n; b.vegetable = "Cabbage"; return b }
    private func until(_ ok: () -> Bool) async { for _ in 0..<200 where !ok() { try? await Task.sleep(nanoseconds: 20_000_000) } }
    /// iCloud, slow on purpose: the newest file comes only when it is given.
    private final class Gate: @unchecked Sendable {
        private let lock = NSLock(); private var open = false; private var answer: Opening.Read = .noFile
        func give(_ r: Opening.Read) { lock.lock(); answer = r; open = true; lock.unlock() }
        func wait() -> Opening.Read { while true { lock.lock(); let o = open, a = answer; lock.unlock(); if o { return a }; usleep(10_000) } }
    }

    func testShowsAtOnceAndLosesNothing() async throws {
        let root = tmp(), gate = Gate(), held = root.appendingPathComponent("Waiting changes.json")
        var old = AppData(); old.batches = [jar("Stays"), jar("Gone elsewhere")]
        var new = old; new.batches.removeLast(); new.batches.append(jar("New elsewhere"))
        let store = Store(root: root, opening: Opening(find: { root }, here: { [old] _ in .data(old) }, newest: { _ in gate.wait() }))
        await until { store.isOpen }
        XCTAssertEqual(store.data.liveBatches.count, 2)
        XCTAssertFalse(store.settled)
        store.save(jar("Mine")); store.saveNow()
        XCTAssertFalse(FileManager.default.fileExists(atPath: Opening.file(in: root).path), "nothing is written before the newest file is read")
        XCTAssertTrue(FileManager.default.fileExists(atPath: held.path))
        gate.give(.data(new))
        await until { store.settled }
        XCTAssertEqual(Set(store.data.liveBatches.map(\.name)), ["Stays", "New elsewhere", "Mine"])
        let written = await store.saveAndWait()
        XCTAssertTrue(written)
        XCTAssertFalse(FileManager.default.fileExists(atPath: held.path))
        XCTAssertEqual(Store.readAll(Opening.file(in: root)).data?.liveBatches.count, 3)
    }

    /// The app was closed before iCloud answered: the kept change goes in at the next start.
    func testKeptChangeSurvivesAClosedApp() async throws {
        let root = tmp(), never = Gate()
        var file = AppData(); file.batches = [jar("Stays")]
        let first = Store(root: root, opening: Opening(find: { root }, here: { [file] _ in .data(file) }, newest: { _ in never.wait() }))
        await until { first.isOpen }
        first.save(jar("Mine")); first.saveNow()
        let again = Store(root: root, opening: Opening(find: { root }, here: { [file] _ in .data(file) }, newest: { _ in never.wait() }))
        await until { again.isOpen }
        XCTAssertEqual(again.data.liveBatches.count, 2, "the kept change shows at once")
        let next = Store(root: root, opening: Opening(find: { root }, here: { [file] _ in .data(file) }, newest: { [file] _ in .data(file) }))
        await until { next.settled }
        XCTAssertEqual(Set(next.data.liveBatches.map(\.name)), ["Stays", "Mine"])
        never.give(.notYet)
    }

    /// A jar removed more than 30 days ago leaves the file for good (before: it came back, and was taken out, without end).
    func testLongRemovedJarStaysGone() throws {
        let root = tmp()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var gone = jar("Long gone"); gone.deletedAt = Date().addingTimeInterval(-40 * 86_400); gone.modifiedAt = gone.deletedAt!
        var file = AppData(); file.batches = [jar("Stays"), gone]
        try JSONEncoder.app.encode(file).write(to: Opening.file(in: root))
        let store = Store(root: root)
        XCTAssertEqual(store.data.batches.map(\.name), ["Stays"])
        XCTAssertEqual(Store.readAll(Opening.file(in: root)).data?.batches.map(\.name), ["Stays"])
    }

    /// A file that is in iCloud but not on this device: the app says so and does not open empty.
    func testNeverOpensEmptyWhileTheFileIsOnItsWay() async throws {
        let root = tmp()
        let store = Store(root: root, opening: Opening(find: { root }, here: { _ in .notYet }, newest: { _ in .notYet }))
        await until { store.notHereYet }
        try? await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertFalse(store.isOpen); XCTAssertFalse(store.settled)
    }
}
