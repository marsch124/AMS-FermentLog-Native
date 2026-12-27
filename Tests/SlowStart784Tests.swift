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

    /// 7.8.5: a restore whose save never reached the shared file is still there at the next start, with everything it put back and took away.
    func testRestoreCutOffWhileSavingHolds() async throws {
        let root = tmp(), fm = FileManager.default
        var copy = AppData(); copy.batches = [jar("Old name"), jar("Removed since")]; copy.batches[0].photos = ["p.jpg"]; copy.settings.people = ["A"]
        var now = copy
        now.batches[0].name = "New name"; now.batches[0].modifiedAt = Date().addingTimeInterval(600)   // the other device's clock runs ahead
        now.batches[1].deletedAt = Date(); now.batches[1].modifiedAt = Date()
        now.batches.append(jar("Made since")); now.settings.people = ["A", "B"]; now.settings.modifiedAt = Date()
        try fm.createDirectory(at: root.appendingPathComponent("Safety copies"), withIntermediateDirectories: true)
        let url = root.appendingPathComponent("the copy.json"); try JSONEncoder.app.encode(copy).write(to: url)
        let opening = Opening(find: { root }, here: { [now] _ in .data(now) }, newest: { [now] _ in .data(now) })
        let store = Store(root: root, opening: opening)
        await until { store.settled }
        // The shared file cannot be written: a folder stands in its place.
        let file = Opening.file(in: root); try? fm.removeItem(at: file)
        try fm.createDirectory(at: file.appendingPathComponent("x"), withIntermediateDirectories: true)
        XCTAssertTrue(store.restore(from: url))
        try fm.removeItem(at: file)
        // Its picture came only into the copies' folder: the next start brings it back.
        try fm.createDirectory(at: root.appendingPathComponent("Safety copies/Photos"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("Photos"), withIntermediateDirectories: true)
        try Data([1]).write(to: root.appendingPathComponent("Safety copies/Photos/p.jpg"))
        let next = Store(root: root, opening: opening)   // the file still has everything as it was before the restore
        await until { next.settled }
        XCTAssertEqual(Set(next.data.liveBatches.map(\.name)), ["Old name", "Removed since"])
        XCTAssertEqual(next.data.settings.people, ["A"])
        let picture = root.appendingPathComponent("Photos/p.jpg").path
        await until { fm.fileExists(atPath: picture) }
        XCTAssertTrue(fm.fileExists(atPath: picture))
        let written = await next.saveAndWait()
        XCTAssertTrue(written)
        XCTAssertEqual(Store.readAll(file).data?.liveBatches.count, 2)
        XCTAssertFalse(fm.fileExists(atPath: root.appendingPathComponent("Waiting changes.json").path))
    }

    /// 7.8.5: a restore keeps what another device added and this one had not read yet; "Before restore" undoes it; an edit after it holds.
    func testRestoreKeepsTheUnreadAndCanBeUndone() throws {
        let root = tmp(), fm = FileManager.default
        let store = Store(root: root)
        store.save(jar("One")); store.saveNow()
        let copy = root.appendingPathComponent("the copy.json"); try JSONEncoder.app.encode(store.data).write(to: copy)
        store.save(jar("Two")); store.saveNow()
        var elsewhere = try XCTUnwrap(Store.readAll(Opening.file(in: root)).data); elsewhere.batches.append(jar("From the Mac"))
        try JSONEncoder.app.encode(elsewhere).write(to: Opening.file(in: root))
        XCTAssertTrue(store.restore(from: copy))
        XCTAssertEqual(Set(store.data.liveBatches.map(\.name)), ["One", "From the Mac"])
        let before = try XCTUnwrap(fm.contentsOfDirectory(at: root.appendingPathComponent("Safety copies"), includingPropertiesForKeys: nil).first { $0.lastPathComponent.hasPrefix("Before restore") })
        XCTAssertTrue(store.restore(from: before))
        XCTAssertTrue(Set(store.data.liveBatches.map(\.name)).isSuperset(of: ["One", "Two"]))
        var b = try XCTUnwrap(store.data.liveBatches.first { $0.name == "Two" }); b.name = "Two, renamed"
        store.save(b); store.saveNow()
        XCTAssertTrue(Store.readAll(Opening.file(in: root)).data?.liveBatches.contains { $0.name == "Two, renamed" } == true)
    }

    /// 7.8.6: everything here was last changed on a device whose clock runs ten minutes ahead; a rename in Your lists and a setting still hold.
    func testListEditsHoldWhenAClockRunsAhead() throws {
        let root = tmp(), ahead = Date().addingTimeInterval(600)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var d = AppData(); var b = jar("One"); b.vegetable = "Kohl"; b.modifiedAt = ahead; d.batches = [b]
        d.settings.customVegetables = ["Kohl"]; d.settings.modifiedAt = ahead
        try JSONEncoder.app.encode(d).write(to: Opening.file(in: root))
        let store = Store(root: root)
        store.update { SettingsListEdit.rename(.vegetable, from: "Kohl", to: "Kohlrabi", in: &$0) }
        store.saveNow()
        var file = try XCTUnwrap(Store.readAll(Opening.file(in: root)).data)
        XCTAssertEqual(file.liveBatches.first?.vegetable, "Kohlrabi")
        XCTAssertFalse(file.settings.customVegetables.contains("Kohl"))
        store.updateSettings { $0.people = ["A"] }; store.saveNow()
        file = try XCTUnwrap(Store.readAll(Opening.file(in: root)).data)
        XCTAssertEqual(file.settings.people, ["A"])
    }

    /// 7.8.6: names a web backup adds to existing settings are still there after a save and a new start.
    func testImportedNamesSurviveTheFirstSave() throws {
        let root = tmp()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var d = AppData(); d.settings.people = ["A"]; d.settings.modifiedAt = Date().addingTimeInterval(-86_400)
        try JSONEncoder.app.encode(d).write(to: Opening.file(in: root))
        let store = Store(root: root)
        var incoming = AppData(); incoming.settings.people = ["B"]; incoming.settings.customVegetables = ["Kohlrabi"]
        store.update { $0 = WebImport.merge(incoming, into: $0) }; store.saveNow()
        let again = Store(root: root)
        XCTAssertEqual(Set(again.data.settings.people), ["A", "B"])
        XCTAssertTrue(again.data.settings.customVegetables.contains("Kohlrabi"))
    }

    /// 7.8.6: two devices gave the same jar the same date: on a save the change made here stays.
    func testSameDateKeepsTheChangeMadeHere() {
        var a = jar("Theirs"); a.modifiedAt = Date(timeIntervalSince1970: 1_000); var b = a; b.name = "Mine"
        XCTAssertEqual(mergeRecords([a], [b]).map(\.name), ["Mine"])
        var here = AppData(), backup = AppData(); here.batches = [a]; backup.batches = [b]
        XCTAssertEqual(WebImport.merge(backup, into: here).batches.map(\.name), ["Theirs"], "the same backup brought in twice changes nothing")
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
