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
public enum HeardSpellingFixer {
    public static func apply(
        _ vocabulary: Vocabulary,
        to text: String,
        isOrdinary: (String) -> Bool = { _ in false }
    ) -> (text: String, fixes: [WordCorrection]) {
        let pairs = vocabulary.terms.flatMap { term in
            term.heard.filter { isPhrase($0) || !isOrdinary($0) }
                .map { WordCorrection(heard: $0, corrected: term.text) }
        }
        var result = text
        var fixes: [WordCorrection] = []
        for pair in pairs.sorted(by: { $0.heard.count > $1.heard.count }) {
            let pattern =
                "(?<![\\p{L}\\p{N}'’-])" + NSRegularExpression.escapedPattern(for: pair.heard)
                + "(?![\\p{L}\\p{N}'’-])"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let range = NSRange(result.startIndex..., in: result)
            guard regex.firstMatch(in: result, range: range) != nil else { continue }
            result = regex.stringByReplacingMatches(
                in: result, range: range,
                withTemplate: NSRegularExpression.escapedTemplate(for: pair.corrected))
            fixes.append(pair)
        }
        let cased = Vocabulary.applyingCase(
            of: vocabulary.terms.map(\.text).filter { !isOrdinary($0) }, to: result)
        for fix in cased.fixes where !fixes.contains(fix) { fixes.append(fix) }
        return (cased.text, fixes)
    }

    /// Several words, or a hyphenated compound ("co-work"): a taught spelling
    /// with more than one part is as deliberate as a phrase.
    private static func isPhrase(_ spelling: String) -> Bool {
        spelling.split(whereSeparator: { $0.isWhitespace || $0 == "-" }).count > 1
    }
}
