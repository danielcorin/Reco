import SpeechVocabulary
import SwiftUI

/// One recent fix as the menu and the Vocabulary window show it.
struct VocabularyFixRow: Identifiable, Equatable {
    let id: UUID
    let heard: String
    let corrected: String
    /// Where the fix came from: Taught, Learned, Nearby text, New rule, Removed.
    let label: String
    let isRemoved: Bool
    let canStopFixing: Bool
}

extension VocabularyFixRow {
    @MainActor
    init(_ fix: PersonalVocabulary.RecentFix, in vocabulary: PersonalVocabulary) {
        self.init(
            id: fix.id,
            heard: fix.correction.heard,
            corrected: fix.correction.corrected,
            label: Self.label(for: fix.kind),
            isRemoved: fix.kind == .forgotten,
            canStopFixing: vocabulary.canRemoveRule(for: fix)
        )
    }

    private static func label(for kind: PersonalVocabulary.RecentFix.Kind) -> String {
        switch kind {
        case .applied(.taught): "Taught"
        case .applied(.learned): "Learned"
        case .applied(.nearbyText): "Nearby text"
        case .learned: "New rule"
        case .forgotten: "Removed"
        }
    }
}

/// The menu's Vocabulary section: the word count and Manage…, then the newest
/// fixes from the word list, each stoppable so an optimistic fix that was
/// wrong never repeats. The full list lives in the Vocabulary window.
struct VocabularySection: View {
    let rows: [VocabularyFixRow]
    let wordCount: Int
    let unavailableReason: String?
    let onManage: () -> Void
    let onStopFixing: (UUID) -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                MenuSectionHeader(title: wordCount == 1 ? "Vocabulary · 1 word" : "Vocabulary · \(wordCount) words")
                Spacer()
                Button(action: onManage) {
                    Label("Manage…", systemImage: "list.bullet")
                        .font(RecoStyle.Font.caption)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("See and edit every word Reco listens for")
            }

            if let unavailableReason {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Word boosting is unavailable.")
                        .help(unavailableReason)
                    Spacer(minLength: 8)
                    Button("Retry", action: onRetry)
                        .controlSize(.small)
                }
                .font(RecoStyle.Font.caption)
            }

            if rows.isEmpty {
                Text("Fixes from your words appear here.")
                    .font(RecoStyle.Font.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(rows) { row in
                        FixRowView(row: row, onStopFixing: { onStopFixing(row.id) })
                    }
                }
            }
        }
    }
}

struct FixRowView: View {
    let row: VocabularyFixRow
    let onStopFixing: () -> Void
    @State private var isHovered = false

    private var showsRemove: Bool { row.canStopFixing && isHovered }

    private var pair: Text {
        Text(row.heard).foregroundStyle(.secondary)
            + Text("  →  ").foregroundStyle(.tertiary)
            + Text(row.corrected)
    }

    var body: some View {
        HStack(spacing: 6) {
            pair
                .strikethrough(row.isRemoved, color: .secondary)
                .font(RecoStyle.Font.detail)
                .lineLimit(1)
                .truncationMode(.middle)
                .help("\(row.heard) → \(row.corrected)")

            Spacer(minLength: 8)

            // The remove button takes the label's place on hover, so the
            // label column stays aligned and nothing shifts.
            ZStack(alignment: .trailing) {
                Text(row.label)
                    .font(RecoStyle.Font.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize()
                    .opacity(showsRemove ? 0 : 1)

                Button(action: onStopFixing) {
                    Label("Stop", systemImage: "xmark.circle.fill")
                        .font(RecoStyle.Font.caption)
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Stop making this fix")
                .opacity(showsRemove ? 1 : 0)
                .disabled(!showsRemove)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) { isHovered = hovering }
        }
        .contextMenu {
            Button("Stop Making This Fix", action: onStopFixing)
                .disabled(!row.canStopFixing)
            Button("Copy “\(row.corrected)”") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(row.corrected, forType: .string)
            }
        }
    }
}
