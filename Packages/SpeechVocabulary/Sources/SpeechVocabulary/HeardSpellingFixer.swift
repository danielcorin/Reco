import Foundation

/// Applies the vocabulary to finished text, for engines that can't check a
/// word against the audio (Whisper transcripts, say). Each heard spelling
/// becomes its term wherever it appears as a whole word or phrase, and terms
/// with capitals get their casing back ("umap" → "UMAP").
///
/// Without the audio, a single ordinary word can't be told apart from a
/// mishearing ("cloud" might really be cloud), so a heard spelling that is one
/// ordinary word is skipped, and so is casing for terms that are ordinary
/// words. A taught phrase always applies, even when each of its words is
/// ordinary: "cloud code" or "rapper ratings" rarely means anything else.
///
/// Building the rules spell-checks and compiles every spelling, so a live
/// transcript builds them once per version of the vocabulary and applies
/// them to each line; applying stays cheap as the list grows.
public struct HeardSpellingFixer: @unchecked Sendable {
    private struct Rule {
        let needle: String
        let regex: NSRegularExpression
        let correction: WordCorrection
    }

    private let replacements: [Rule]
    private let casings: [Rule]

    /// Terms whose mishearings these rules can't fully fix, in vocabulary
    /// order: those with no heard spellings, and those with a heard spelling
    /// that is one ordinary word and so is skipped. An engine that can be
    /// biased before it transcribes (a Whisper prompt) needs only these.
    public let uncoveredTerms: [String]

    public init(_ vocabulary: Vocabulary, isOrdinary: (String) -> Bool = { _ in false }) {
        var uncovered: [String] = []
        let pairs = vocabulary.terms.flatMap { term in
            let applied = term.heard.filter { Self.isPhrase($0) || !isOrdinary($0) }
            if applied.isEmpty || applied.count < term.heard.count { uncovered.append(term.text) }
            return applied.map { WordCorrection(heard: $0, corrected: term.text) }
        }
        uncoveredTerms = uncovered
        replacements = pairs.sorted { $0.heard.count > $1.heard.count }.compactMap { pair in
            Self.rule(for: pair.heard, boundary: "\\p{L}\\p{N}'’-", correction: pair)
        }
        casings = vocabulary.terms.map(\.text)
            .filter { $0.contains(where: \.isUppercase) && !isOrdinary($0) }
            .sorted { $0.count > $1.count }
            .compactMap { term in
                Self.rule(for: term, boundary: "\\p{L}\\p{N}", correction: WordCorrection(heard: term, corrected: term))
            }
    }

    public var isEmpty: Bool { replacements.isEmpty && casings.isEmpty }

    /// One-off use; a live transcript should keep a fixer and call `apply(to:)`.
    public static func apply(
        _ vocabulary: Vocabulary,
        to text: String,
        isOrdinary: (String) -> Bool = { _ in false }
    ) -> (text: String, fixes: [WordCorrection]) {
        HeardSpellingFixer(vocabulary, isOrdinary: isOrdinary).apply(to: text)
    }

    public func apply(to text: String) -> (text: String, fixes: [WordCorrection]) {
        var result = text
        var fixes: [WordCorrection] = []
        // A plain search of the lowercased line rules out almost every rule
        // before any regular expression runs.
        var lowered = result.lowercased()
        for rule in replacements where lowered.contains(rule.needle) {
            let range = NSRange(result.startIndex..., in: result)
            guard rule.regex.firstMatch(in: result, range: range) != nil else { continue }
            result = rule.regex.stringByReplacingMatches(
                in: result, range: range,
                withTemplate: NSRegularExpression.escapedTemplate(for: rule.correction.corrected))
            lowered = result.lowercased()
            fixes.append(rule.correction)
        }
        for rule in casings where lowered.contains(rule.needle) {
            let term = rule.correction.corrected
            let matches = rule.regex.matches(in: result, range: NSRange(result.startIndex..., in: result))
            for match in matches.reversed() {
                guard let range = Range(match.range, in: result) else { continue }
                let found = String(result[range])
                guard found != term else { continue }
                result.replaceSubrange(range, with: term)
                let fix = WordCorrection(heard: found, corrected: term)
                if !fixes.contains(fix) { fixes.append(fix) }
            }
        }
        return (result, fixes)
    }

    private static func rule(for text: String, boundary: String, correction: WordCorrection) -> Rule? {
        let pattern =
            "(?<![\(boundary)])" + NSRegularExpression.escapedPattern(for: text) + "(?![\(boundary)])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        return Rule(needle: text.lowercased(), regex: regex, correction: correction)
    }

    /// Several words, or a hyphenated compound ("co-work"): a taught spelling
    /// with more than one part is as deliberate as a phrase.
    private static func isPhrase(_ spelling: String) -> Bool {
        spelling.split(whereSeparator: { $0.isWhitespace || $0 == "-" }).count > 1
    }
}
