import AppKit
import SpeechVocabulary
import SwiftUI

/// The Vocabulary window: every word Reco listens for, opened from the menu's
/// Manage… button. The shared file stays the source of truth; this window
/// reloads whenever it changes.
@MainActor
final class VocabularyWindowController: NSWindowController {
    init(vocabulary: PersonalVocabulary) {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: NSSize(width: 460, height: 560)),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Vocabulary"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 400, height: 420)
        window.contentView = NSHostingView(rootView: VocabularyWindowView(vocabulary: vocabulary))
        window.center()
        window.setFrameAutosaveName("RecoVocabulary")
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        showWindow(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct VocabularyWindowView: View {
    @ObservedObject var vocabulary: PersonalVocabulary
    @State private var word = ""
    @State private var heard = ""
    @State private var search = ""
    @State private var message: String?
    @FocusState private var wordFocused: Bool

    private var terms: [VocabularyTerm] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return vocabulary.vocabulary.terms
            .filter { term in
                query.isEmpty || term.text.localizedCaseInsensitiveContains(query)
                    || term.heard.contains { $0.localizedCaseInsensitiveContains(query) }
            }
            .sorted { $0.text.localizedCaseInsensitiveCompare($1.text) == .orderedAscending }
    }

    var body: some View {
        VStack(spacing: 0) {
            addForm
            Divider()
            listHeader
            Divider()
            termList
            if !vocabulary.recentFixes.isEmpty {
                Divider()
                recentFixes
            }
            Divider()
            footer
        }
        .font(RecoStyle.Font.body)
        .onAppear { wordFocused = true }
    }

    // MARK: Add

    private var addForm: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("Word or phrase", text: $word)
                    .focused($wordFocused)
                    .frame(width: 150)
                TextField("Heard as, like Clawd, Cloud", text: $heard)
                Button("Add", action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .textFieldStyle(.roundedBorder)
            // Reserved so a message never moves the list.
            Text(message ?? " ")
                .font(RecoStyle.Font.caption)
                .foregroundStyle(.red)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(message ?? "")
        }
        .padding(.horizontal, RecoStyle.menuPadding)
        .padding(.top, RecoStyle.menuPadding)
        .padding(.bottom, 6)
    }

    private func add() {
        do {
            try vocabulary.teach(word, heard: Self.spellings(in: heard))
            word = ""
            heard = ""
            message = nil
            wordFocused = true
        } catch {
            message = error.localizedDescription
        }
    }

    static func spellings(in text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    // MARK: List

    private var listHeader: some View {
        HStack(spacing: 12) {
            Text(countLabel)
                .font(RecoStyle.Font.caption)
                .foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.tertiary)
                TextField("Search", text: $search)
                    .textFieldStyle(.plain)
            }
            .font(RecoStyle.Font.detail)
            .frame(width: 160)
        }
        .padding(.horizontal, RecoStyle.menuPadding)
        .padding(.vertical, 8)
    }

    private var countLabel: String {
        if let error = vocabulary.loadError { return "Couldn’t read the file: \(error)" }
        let count = vocabulary.vocabulary.terms.count
        return count == 1 ? "1 word" : "\(count) words"
    }

    @ViewBuilder
    private var termList: some View {
        if terms.isEmpty {
            Text(search.isEmpty ? "No words yet. Add one above." : "No matches.")
                .font(RecoStyle.Font.detail)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(terms, id: \.text) { term in
                        TermRow(
                            term: term,
                            onSetHeard: { spellings in
                                do {
                                    try vocabulary.setHeard(spellings, for: term)
                                    message = nil
                                } catch {
                                    message = error.localizedDescription
                                }
                            },
                            onRemoveHeard: { vocabulary.removeHeard($0, from: term) },
                            onRemove: { vocabulary.remove(term) }
                        )
                        Divider().padding(.leading, RecoStyle.menuPadding)
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    // MARK: Recent

    private var recentFixes: some View {
        VStack(alignment: .leading, spacing: 6) {
            MenuSectionHeader(title: "Recent fixes")
            VStack(alignment: .leading, spacing: 4) {
                ForEach(vocabulary.recentFixes.map { VocabularyFixRow($0, in: vocabulary) }) { row in
                    FixRowView(row: row, onStopFixing: { vocabulary.removeRule(forFixWithID: row.id) })
                }
            }
        }
        .padding(.horizontal, RecoStyle.menuPadding)
        .padding(.vertical, 10)
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Button(action: vocabulary.openFile) {
                Label("Open vocabulary.toml", systemImage: "square.and.pencil")
                    .font(RecoStyle.Font.caption)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(vocabulary.store.fileURL.path)
            Spacer()
            Text("Shared with other speech apps")
                .font(RecoStyle.Font.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, RecoStyle.menuPadding)
        .padding(.vertical, 10)
    }
}

/// One word: its text, the spellings it replaces, and where it came from.
/// Hover shows Edit and Remove in the source label's place, so nothing shifts.
private struct TermRow: View {
    let term: VocabularyTerm
    let onSetHeard: ([String]) -> Void
    let onRemoveHeard: (String) -> Void
    let onRemove: () -> Void

    @State private var isHovered = false
    @State private var isEditing = false
    @State private var draft = ""
    @FocusState private var draftFocused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(term.text)
                    .font(RecoStyle.Font.bodyEmphasized)
                    .textSelection(.enabled)
                if isEditing {
                    TextField("Heard as, separated by commas", text: $draft)
                        .textFieldStyle(.roundedBorder)
                        .font(RecoStyle.Font.detail)
                        .focused($draftFocused)
                        .onSubmit(commit)
                        .onExitCommand { isEditing = false }
                } else if !term.heard.isEmpty {
                    Text("Heard as \(term.heard.joined(separator: ", "))")
                        .font(RecoStyle.Font.detail)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            ZStack(alignment: .trailing) {
                Text(term.source == .taught ? "Taught" : "Learned")
                    .font(RecoStyle.Font.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize()
                    .opacity(isHovered && !isEditing ? 0 : 1)
                HStack(spacing: 8) {
                    iconButton("pencil", help: "Edit heard spellings", action: startEditing)
                    iconButton("xmark.circle.fill", help: "Remove \(term.text)", action: onRemove)
                }
                .opacity(isHovered && !isEditing ? 1 : 0)
                .disabled(!isHovered || isEditing)
            }
        }
        .padding(.horizontal, RecoStyle.menuPadding)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) { isHovered = hovering }
        }
        .onTapGesture(count: 2, perform: startEditing)
        .contextMenu {
            Button("Edit Heard Spellings…", action: startEditing)
            if !term.heard.isEmpty {
                Menu("Remove Heard Spelling") {
                    ForEach(term.heard, id: \.self) { spelling in
                        Button(spelling) { onRemoveHeard(spelling) }
                    }
                }
            }
            Divider()
            Button("Copy “\(term.text)”") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(term.text, forType: .string)
            }
            Button("Remove Word", action: onRemove)
        }
    }

    private func startEditing() {
        draft = term.heard.joined(separator: ", ")
        isEditing = true
        draftFocused = true
    }

    private func commit() {
        isEditing = false
        let spellings = VocabularyWindowView.spellings(in: draft)
        guard spellings != term.heard else { return }
        onSetHeard(spellings)
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(RecoStyle.Font.detail)
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
