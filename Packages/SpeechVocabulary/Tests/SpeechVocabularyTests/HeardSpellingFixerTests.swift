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

    func testOneFixerAppliesToManyLinesAndScales() throws {
        var vocabulary = try vocabulary()
        for index in 0..<500 { try vocabulary.add("Term\(index)", heard: ["heard thing \(index)"]) }
        let fixer = HeardSpellingFixer(vocabulary)
        XCTAssertEqual(fixer.apply(to: "Ask clawd.").text, "Ask Claude.")
        XCTAssertEqual(fixer.apply(to: "About heard thing 42 and umap.").text, "About Term42 and UMAP.")

        let start = Date()
        for _ in 0..<200 { _ = fixer.apply(to: "A typical line of a coaching transcript with nothing to fix in it.") }
        // Generous for a debug build on a busy machine; it guards against
        // going back to compiling every rule for every line.
        XCTAssertLessThan(Date().timeIntervalSince(start), 3, "200 lines against 500 rules")
    }

    func testUncoveredTermsAreThoseReplacementCantFullyFix() throws {
        var vocabulary = Vocabulary()
        try vocabulary.add("Claude", heard: ["Clawd", "clod"])  // clod is ordinary: skipped
        try vocabulary.add("Claude Code", heard: ["cloud code"])  // a phrase: covered
        try vocabulary.add("Airbnb")  // nothing to replace
        try vocabulary.add("Jira", heard: ["Gira"])  // covered
        let fixer = HeardSpellingFixer(vocabulary, isOrdinary: { $0.lowercased() == "clod" })
        XCTAssertEqual(fixer.uncoveredTerms, ["Claude", "Airbnb"])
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
