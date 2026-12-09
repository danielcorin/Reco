import Foundation

#if canImport(AppKit)
    import AppKit
#elseif canImport(UIKit)
    import UIKit
#endif

/// Whether a word is in the English spelling dictionary. Learning skips swaps
/// between ordinary words ("their" → "there" depends on the sentence), and
/// fixes in finished text skip heard spellings that are ordinary words.
///
/// English only: left to identify languages itself, the spell checker
/// accepts any word from any dictionary it has, so "Gira" (Spanish) and
/// "Nidi" (Italian) passed as ordinary.
public enum OrdinaryWords {
    @MainActor
    public static func contains(_ word: String) -> Bool {
        #if canImport(AppKit)
            var wordCount = 0
            let misspelled = NSSpellChecker.shared.checkSpelling(
                of: word, startingAt: 0, language: "en", wrap: false, inSpellDocumentWithTag: 0,
                wordCount: &wordCount)
            return misspelled.location == NSNotFound
        #elseif canImport(UIKit)
            let range = NSRange(location: 0, length: (word as NSString).length)
            let misspelled = UITextChecker().rangeOfMisspelledWord(
                in: word, range: range, startingAt: 0, wrap: false, language: "en")
            return misspelled.location == NSNotFound
        #else
            return false
        #endif
    }

    /// True when every word of a phrase is ordinary.
    @MainActor
    public static func containsAll(of phrase: String) -> Bool {
        let words = phrase.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        return !words.isEmpty && words.allSatisfy(contains)
    }
}
