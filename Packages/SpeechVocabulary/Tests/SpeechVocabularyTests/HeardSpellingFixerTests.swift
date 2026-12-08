import XCTest

@testable import SpeechVocabulary

final class HeardSpellingFixerTests: XCTestCase {
    private func vocabulary() throws -> Vocabulary {
        var vocabulary = Vocabulary()
        try vocabulary.add("Claude", heard: ["Clawd", "cloud"])
        try vocabulary.add("UMAP", heard: ["you map"])
        try vocabulary.add("Parakeet", heard: ["Para keet"])
        return vocabulary
    }

    func testReplacesHeardSpellingsAsWholeWords() throws {
        let result = HeardSpellingFixer.apply(
            try vocabulary(), to: "Ask clawd. Clawdia stays. Para keet and umap work.")
        XCTAssertEqual(result.text, "Ask Claude. Clawdia stays. Parakeet and UMAP work.")
        XCTAssertEqual(
            Set(result.fixes),
            [
                WordCorrection(heard: "Clawd", corrected: "Claude"),
                WordCorrection(heard: "Para keet", corrected: "Parakeet"),
                WordCorrection(heard: "umap", corrected: "UMAP"),
            ])
    }

    func testSkipsOrdinaryHeardSpellingsAndCasing() throws {
        let ordinary: Set<String> = ["cloud", "you map", "parakeet"]
        let result = HeardSpellingFixer.apply(
            try vocabulary(), to: "The cloud, you map, a parakeet.",
            isOrdinary: { ordinary.contains($0.lowercased()) })
        XCTAssertEqual(result.text, "The cloud, you map, a parakeet.")
        XCTAssertEqual(result.fixes, [])
    }

    func testLeavesTextWithoutMatchesAlone() throws {
        let result = HeardSpellingFixer.apply(try vocabulary(), to: "Nothing to fix here.")
        XCTAssertEqual(result.text, "Nothing to fix here.")
        XCTAssertTrue(result.fixes.isEmpty)
    }
}
