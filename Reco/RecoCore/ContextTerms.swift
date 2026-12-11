import Foundation

/// Picks words from the text around the cursor that are worth listening for:
/// names, product and code identifiers, and acronyms. Ordinary words are left
/// out because Parakeet already gets them right and boosting them only invites
/// false replacements.
public enum ContextTerms {
    public static let defaultLimit = 20

    /// The spelling similarity a word taken from nearby text needs before it
    /// may replace what was heard. Similarity is one minus the edit distance
    /// over the longer length, so a flat 0.9 demands an exact match for any
    /// word of nine letters or fewer. A word of six letters or more may be
    /// off by one letter ("Amarchy" → "Omarchy"); shorter words, where one
    /// letter makes a different word, must match exactly apart from case and
    /// spacing ("fluid audio" → "FluidAudio").
    public static func minSimilarity(for term: String) -> Float {
        let length = term.filter { $0.isLetter || $0.isNumber }.count
        guard length >= 6 else { return 0.9 }
        // Just under (n-1)/n, so float rounding never blocks a one-letter miss.
        return min(0.9, Float(length - 1) / Float(length) - 0.001)
    }

    /// Candidate terms, nearest to the cursor first.
    ///
    /// - Parameter isOrdinaryWord: whether a lowercase word is in the
    ///   dictionary. When given, a lowercase word that isn't ("omarchy",
    ///   "kubectl") is a candidate too.
    public static func extract(
        before: String,
        after: String,
        title: String? = nil,
        limit: Int = defaultLimit,
        isOrdinaryWord: ((String) -> Bool)? = nil
    ) -> [String] {
        // Nearest first: walk `before` backward from the cursor, then `after`
        // forward, then the window title.
        let ranked =
            candidates(in: before, isOrdinaryWord: isOrdinaryWord).reversed()
            + candidates(in: after, isOrdinaryWord: isOrdinaryWord)
            + candidates(in: title ?? "", isOrdinaryWord: isOrdinaryWord)
        var seen: Set<String> = []
        var result: [String] = []
        for term in ranked where seen.insert(term.lowercased()).inserted {
            result.append(term)
            if result.count == limit { break }
        }
        return result
    }

    static func candidates(in text: String, isOrdinaryWord: ((String) -> Bool)? = nil) -> [String] {
        var result: [String] = []
        var current = ""
        // The last non-space character before the current word tells a
        // capitalized name apart from a capitalized sentence opener.
        var precedingMark: Character?
        var lastNonSpace: Character?

        func flush() {
            var word = current.trimmingCharacters(in: CharacterSet(charactersIn: "-'’_"))
            current = ""
            if word.hasSuffix("'s") || word.hasSuffix("’s") { word.removeLast(2) }
            if isInteresting(word, sentenceInitial: startsSentence(precedingMark))
                || isUncommonLowercase(word, isOrdinaryWord: isOrdinaryWord)
            {
                result.append(word)
            }
        }

        for character in text {
            if character.isLetter || character.isNumber || "-_'’".contains(character) {
                if current.isEmpty { precedingMark = lastNonSpace }
                current.append(character)
            } else if !current.isEmpty {
                flush()
            }
            if character.isNewline {
                lastNonSpace = "\n"
            } else if !character.isWhitespace {
                lastNonSpace = character
            }
        }
        if !current.isEmpty { flush() }
        return result
    }

    static func isInteresting(_ word: String, sentenceInitial: Bool) -> Bool {
        let base = word
        guard base.count >= 3, base.count <= 40 else { return false }
        let letters = base.filter(\.isLetter)
        guard !letters.isEmpty else { return false }

        let uppercaseCount = letters.filter(\.isUppercase).count
        let hasDigit = base.contains(where: \.isNumber)
        let hasInnerUppercase = letters.dropFirst().contains(where: \.isUppercase)

        if base.contains("_") { return true }
        if hasDigit {
            // H100, iOS18, 120Hz and gpt-4o, but not durations, sizes, or counts
            // (29s, 12m, 10px, 256-world) or a lone letter on a number (s701).
            if letters.contains(where: \.isUppercase) { return true }
            return !base.first!.isNumber && letters.count >= 2
        }
        // Acronyms (JSON, NASA) and inner capitals (FluidAudio, iPhone).
        if uppercaseCount == letters.count { return letters.count >= 3 }
        if hasInnerUppercase { return true }
        // A capitalized word mid-sentence is usually a name.
        if letters.first!.isUppercase, !sentenceInitial, base.count >= 4 {
            return !commonCapitalized.contains(base)
        }
        return false
    }

    /// A lowercase word the dictionary doesn't know, checked only when there
    /// is a dictionary to ask.
    static func isUncommonLowercase(_ word: String, isOrdinaryWord: ((String) -> Bool)?) -> Bool {
        guard let isOrdinaryWord, word.count >= 4, word.count <= 40,
            word.allSatisfy({ $0.isLetter && $0.isLowercase })
        else { return false }
        return !isOrdinaryWord(word)
    }

    private static func startsSentence(_ preceding: Character?) -> Bool {
        guard let preceding else { return true }
        return ".!?…\n:•*#>-\"“(".contains(preceding)
    }

    private static let commonCapitalized: Set<String> = [
        "This", "That", "These", "Those", "There", "Then", "When", "What", "Where", "Which",
        "With", "From", "Your", "They", "Their", "About", "After", "Before", "Also", "Just",
        "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday",
    ]
}
