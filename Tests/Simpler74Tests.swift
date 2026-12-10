import XCTest
@testable import AMSFermentLog

/// 7.4: the simpler-jar rules — kind guess, steps per kind, own steps, taste line, dry-salt guess, fact line.
final class Simpler74Tests: XCTestCase {
    private func jar(name: String = "", veg: String = "Carrot", water: Double? = 0, additions: [String] = [], notes: String = "") -> Batch {
        var b = Batch(); b.name = name; b.vegetable = veg; b.waterMl = water; b.additions = additions; b.notes = notes
        return b
    }

    func testGuessKind() {
        XCTAssertEqual(Logic.guessKind(jar(name: "My KIMCHI")), .kimchi)
        XCTAssertEqual(Logic.guessKind(jar(veg: "Radish", additions: ["Gochugaru"])), .kimchi)
        XCTAssertEqual(Logic.guessKind(jar(veg: "Radish", additions: ["Fish sauce"])), .kimchi)
        XCTAssertEqual(Logic.guessKind(jar(veg: "Radish", notes: "kimchi style")), .kimchi)
        XCTAssertEqual(Logic.guessKind(jar(name: "Red kraut")), .sauerkraut)
        XCTAssertEqual(Logic.guessKind(jar(veg: "Cabbage")), .sauerkraut)
        XCTAssertEqual(Logic.guessKind(jar(veg: "Carrot", water: 800)), .pickles)
        XCTAssertEqual(Logic.guessKind(jar(veg: "Carrot", water: 0)), .other)
    }

    func testStepsPerKind() {
        XCTAssertEqual(Logic.steps(for: .kimchi), ["Salt the leaves", "Rest 2 h", "Rinse 3 times", "Made the paste", "Mixed in the paste", "Packed the jar"])
        XCTAssertEqual(Logic.steps(for: .sauerkraut), ["Cut", "Weighed", "Salted", "Massaged", "Packed", "Weighed down"])
        XCTAssertEqual(Logic.steps(for: .pickles), ["Cut", "Made the brine", "Packed the jar", "Poured in the brine", "Weighed down", "Closed the lid"])
        XCTAssertEqual(Logic.steps(for: .other), ["Weighed", "Cut", "Salted", "Packed the jar", "Weighed down", "Closed the lid"])
        XCTAssertEqual(Logic.FermentKind.allCases.map(\.title), ["Kimchi", "Sauerkraut", "Pickles", "Other"])
    }

    func testRecentOwnStepsSkipsBuiltIns() {
        var b = jar()
        func step(_ t: String, _ time: String) -> Step { Step(date: "2026-12-01", time: time, text: t) }
        b.steps = [step("Rest 2 h", "08:00"), step("Massaged", "09:00"), step("Tied a cloth", "10:00"),
                   step("Stirred", "11:00"), step("Shook it", "12:00"), step("Tasted", "13:00")]
        let own = Logic.recentOwnSteps([b])
        XCTAssertEqual(own, ["Tasted", "Shook it", "Stirred"])
    }

    func testTasteLine() {
        XCTAssertEqual(Logic.tasteLine(words: ["Crunchy", "Salty"], own: ""), "Salty, crunchy")
        XCTAssertEqual(Logic.tasteLine(words: ["Crunchy", "Salty"], own: "  Smells great "), "Salty, crunchy. Smells great")
        XCTAssertEqual(Logic.tasteLine(words: [], own: "Smells great"), "Smells great")
        XCTAssertEqual(Logic.tasteLine(words: [], own: ""), "")
    }

    func testLooksDrySalted() {
        XCTAssertTrue(Logic.looksDrySalted(name: "Kimchi batch", vegetable: "Radish"))
        XCTAssertTrue(Logic.looksDrySalted(name: "Sauerkraut", vegetable: ""))
        XCTAssertTrue(Logic.looksDrySalted(name: "", vegetable: "Cabbage"))
        XCTAssertFalse(Logic.looksDrySalted(name: "Carrot sticks", vegetable: "Carrot"))
    }

    func testFactsPartsBrine() {
        var b = jar(veg: "Carrot", water: 1000)
        b.form = "Sticks"; b.vegGrams = 1200; b.saltGrams = 25; b.roomTempC = 19
        let parts = Logic.factsParts(b)
        XCTAssertEqual(parts.map(\.text), ["Carrot", "Sticks", "1200 g", "brine 2.4 %", "19 °C"])
        XCTAssertTrue(parts[3].good)
    }

    func testFactsPartsDryAndSkipsEmpty() {
        var b = jar(veg: "Cabbage", water: 0)
        b.form = ""; b.vegGrams = 1000; b.saltGrams = 25; b.roomTempC = nil
        let parts = Logic.factsParts(b)
        XCTAssertEqual(parts.map(\.text), ["Cabbage", "1000 g", "salt 2.5 % of veg"])
    }
}
