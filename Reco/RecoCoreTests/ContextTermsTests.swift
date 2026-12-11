import XCTest

@testable import RecoCore

final class ContextTermsTests: XCTestCase {
    func testPicksNamesIdentifiersAndAcronyms() {
        let terms = ContextTerms.extract(
            before: "Today I asked Priya about the FluidAudio upgrade and the JSON parser in gpt-4o_eval.",
            after: ""
        )
        XCTAssertEqual(Set(terms), ["Priya", "FluidAudio", "JSON", "gpt-4o_eval"])
    }

    func testSkipsSentenceOpenersAndOrdinaryWords() {
        let terms = ContextTerms.extract(before: "Then we shipped it. Later we rested.\nAnother line", after: "")
        XCTAssertEqual(terms, [])
    }

    func testNearestToCursorFirstAndDeduplicated() {
        let terms = ContextTerms.extract(
            before: "ask Priya and then Marcus",
            after: " and Marcus or Kenji",
            title: "Notes about Quinn",
            limit: 3
        )
        XCTAssertEqual(terms, ["Marcus", "Priya", "Kenji"])
    }

    func testPossessivesAndShortWords() {
        XCTAssertEqual(ContextTerms.extract(before: "see Priya's notes on an AB test", after: ""), ["Priya"])
    }

    func testNumbersCountOnlyAsPartOfANameOrIdentifier() {
        let terms = ContextTerms.extract(
            before: "Worked 19m 39s on the H100 with iOS18 and gpt-4o at 120Hz, s701 and 256-world, 10px wide.",
            after: ""
        )
        XCTAssertEqual(Set(terms), ["H100", "iOS18", "gpt-4o", "120Hz"])
    }

    func testLowercaseWordsOutsideTheDictionaryWithOne() {
        let dictionary: Set<String> = ["switched", "laptop", "over", "last", "week", "with"]
        let terms = ContextTerms.extract(
            before: "switched my laptop over to omarchy last week with tmux",
            after: "",
            isOrdinaryWord: { dictionary.contains($0) }
        )
        XCTAssertEqual(terms, ["tmux", "omarchy"])
        XCTAssertEqual(ContextTerms.extract(before: "switched to omarchy", after: ""), [])
    }

    func testLongNearbyWordsMayBeOffByOneLetter() {
        func similarity(_ a: String, _ b: String) -> Float {
            let a = Array(a.lowercased())
            let b = Array(b.lowercased())
            var row = Array(0...b.count)
            for i in 1...a.count {
                var previous = row[0]
                row[0] = i
                for j in 1...b.count {
                    let current = row[j]
                    row[j] = min(row[j] + 1, row[j - 1] + 1, previous + (a[i - 1] == b[j - 1] ? 0 : 1))
                    previous = current
                }
            }
            return 1 - Float(row[b.count]) / Float(max(a.count, b.count))
        }
        XCTAssertGreaterThanOrEqual(similarity("Amarchy", "Omarchy"), ContextTerms.minSimilarity(for: "Omarchy"))
        XCTAssertGreaterThanOrEqual(similarity("Hyperland", "Hyprland"), ContextTerms.minSimilarity(for: "Hyprland"))
        XCTAssertGreaterThanOrEqual(similarity("Garsia", "Garcia"), ContextTerms.minSimilarity(for: "Garcia"))
        // Two letters off, or one letter off a short word, is a different word.
        XCTAssertLessThan(similarity("Wamarkey", "Omarchy"), ContextTerms.minSimilarity(for: "Omarchy"))
        XCTAssertLessThan(similarity("Hegal", "Hegel"), ContextTerms.minSimilarity(for: "Hegel"))
        XCTAssertEqual(ContextTerms.minSimilarity(for: "FluidAudio"), 0.899, accuracy: 0.0001)
        XCTAssertEqual(ContextTerms.minSimilarity(for: "Notes"), 0.9)
    }
}
