import Foundation

/// Finds the span that replaced an inserted transcript, by locating the text
/// that was on either side of it when it was inserted.
public enum EditRecovery {
    public static let anchorLength = 24

    /// - Parameters:
    ///   - region: Current text of the field around the insertion point.
    ///   - beforeAnchor: Text that ended right before the insertion, or empty
    ///     when the insertion began the field.
    ///   - afterAnchor: Text that began right after it, or empty when the
    ///     insertion ended the field.
    ///   - regionStartsField / regionEndsField: whether `region` reaches the
    ///     field's start or end, which an empty anchor requires.
    public static func editedSpan(
        in region: String,
        beforeAnchor: String,
        afterAnchor: String,
        regionStartsField: Bool,
        regionEndsField: Bool,
        maxLength: Int
    ) -> String? {
        let start: String.Index
        if beforeAnchor.isEmpty {
            guard regionStartsField else { return nil }
            start = region.startIndex
        } else {
            guard let found = region.range(of: beforeAnchor) else { return nil }
            start = found.upperBound
        }

        let end: String.Index
        if afterAnchor.isEmpty {
            guard regionEndsField else { return nil }
            end = region.endIndex
        } else {
            guard let found = region.range(of: afterAnchor, range: start..<region.endIndex) else { return nil }
            end = found.lowerBound
        }

        let span = String(region[start..<end])
        return span.count <= maxLength ? span : nil
    }

    /// The anchor to remember on each side of an insertion.
    public static func anchors(for context: InsertionContext) -> (before: String, after: String) {
        (String(context.before.suffix(anchorLength)), String(context.after.prefix(anchorLength)))
    }
}

