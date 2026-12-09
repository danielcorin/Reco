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

    func testSkipsSingleOrdinaryWordsAndCasingButAppliesPhrases() throws {
        let ordinary: Set<String> = ["cloud", "you", "map", "parakeet", "rapper", "ratings"]
        var vocabulary = try vocabulary()
        try vocabulary.add("RapidRatings", heard: ["rapper ratings"])
        let result = HeardSpellingFixer.apply(
            vocabulary, to: "The cloud, you map, a parakeet, Rapper Ratings.",
            isOrdinary: { spelling in
                spelling.lowercased().split(separator: " ").allSatisfy { ordinary.contains(String($0)) }
            })
        XCTAssertEqual(result.text, "The cloud, UMAP, a parakeet, RapidRatings.")
        XCTAssertEqual(
            Set(result.fixes),
            [
                WordCorrection(heard: "you map", corrected: "UMAP"),
                WordCorrection(heard: "rapper ratings", corrected: "RapidRatings"),
            ])
    }

    func testLeavesTextWithoutMatchesAlone() throws {
        let result = HeardSpellingFixer.apply(try vocabulary(), to: "Nothing to fix here.")
        XCTAssertEqual(result.text, "Nothing to fix here.")
        XCTAssertTrue(result.fixes.isEmpty)
    }

    func testAppliesHyphenatedSpellingsLikePhrases() throws {
        var vocabulary = Vocabulary()
        try vocabulary.add("Cowork", heard: ["co-work"])
        let result = HeardSpellingFixer.apply(
            vocabulary, to: "Set up a co-work task.", isOrdinary: { _ in true })
        XCTAssertEqual(result.text, "Set up a Cowork task.")
    }
}

final class OrdinaryWordsTests: XCTestCase {
    @MainActor
    func testChecksEnglishOnly() {
        XCTAssertTrue(OrdinaryWords.contains("their"))
        XCTAssertTrue(OrdinaryWords.containsAll(of: "rapper ratings"))
        // Spanish and invented words aren't ordinary English.
        XCTAssertFalse(OrdinaryWords.contains("gira"))
        XCTAssertFalse(OrdinaryWords.contains("clawd"))
    }
}
