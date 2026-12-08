import Foundation
import TOML

/// Reads and writes `$XDG_CONFIG_HOME/speech/vocabulary.toml`, the word list
/// every app that transcribes speech shares. Several apps and their CLIs write
/// it, and people edit it by hand: each change rereads the file under an
/// exclusive lock and writes it atomically, so no writer overwrites another's
/// change.
public struct VocabularyStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL = Self.defaultFileURL()) {
        self.fileURL = fileURL
    }

    public static func defaultFileURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let base: URL
        if let configured = environment["XDG_CONFIG_HOME"], configured.hasPrefix("/") {
            base = URL(fileURLWithPath: configured, isDirectory: true)
        } else {
            base = homeDirectory.appendingPathComponent(".config", isDirectory: true)
        }
        return base.appendingPathComponent("speech", isDirectory: true)
            .appendingPathComponent("vocabulary.toml")
    }

    /// A missing file means an empty vocabulary.
    public func load() throws -> Vocabulary {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return Vocabulary() }
        do {
            let file = try TOMLDecoder().decode(VocabularyFile.self, from: Data(contentsOf: fileURL))
            var vocabulary = Vocabulary()
            for term in file.term {
                try vocabulary.add(term.text, heard: term.heard, source: term.source)
            }
            return vocabulary
        } catch {
            throw VocabularyError.invalidFile(path: fileURL.path, reason: String(describing: error))
        }
    }

    /// Rereads the file, applies `change`, and writes the result.
    @discardableResult
    public func update(_ change: (inout Vocabulary) throws -> Void) throws -> Vocabulary {
        try locked {
            var vocabulary = try load()
            let original = vocabulary
            try change(&vocabulary)
            if vocabulary != original { try save(vocabulary) }
            return vocabulary
        }
    }

    /// Merges another vocabulary file into this one and deletes it, for a
    /// one-time move from an app's own file. Merging is `Vocabulary.add`, so
    /// nothing in either file is lost. Returns whether a file was merged.
    @discardableResult
    public func absorb(_ other: URL) throws -> Bool {
        guard other.standardizedFileURL != fileURL.standardizedFileURL,
            FileManager.default.fileExists(atPath: other.path)
        else { return false }
        let incoming = try VocabularyStore(fileURL: other).load()
        try update { vocabulary in
            for term in incoming.terms {
                try vocabulary.add(term.text, heard: term.heard, source: term.source)
            }
        }
        try FileManager.default.removeItem(at: other)
        return true
    }

    /// Writes a file with only the explanatory header and an example, for
    /// someone opening the vocabulary to edit by hand. An existing file is
    /// left alone.
    public func writeTemplateIfMissing() throws {
        try locked {
            guard !FileManager.default.fileExists(atPath: fileURL.path) else { return }
            let example = """
                # Example:
                # [[term]]
                # text = "Parakeet"
                # heard = ["Paraquito", "Para keet"]
                # source = "taught"

                """
            try write(Data((Self.header + example).utf8))
        }
    }

    private func save(_ vocabulary: Vocabulary) throws {
        if vocabulary.isEmpty {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.removeItem(at: fileURL)
            }
            return
        }
        var data = Data(Self.header.utf8)
        data.append(try TOMLEncoder().encode(VocabularyFile(term: vocabulary.terms)))
        try write(data)
    }

    private static let header = """
        # Speech vocabulary
        # Words your speech-to-text apps listen for. `heard` lists spellings a model
        # wrote instead, which apps replace with the word.
        # source = "taught" (you added it) or "learned" (picked up from your edits).
        # Shared by every app that reads it; edit it here or in any of them.

        """

    /// Runs `body` holding an exclusive lock on `vocabulary.lock` beside the
    /// file, shared by every process that writes it.
    private func locked<T>(_ body: () throws -> T) throws -> T {
        try prepareDirectory()
        let lockPath = fileURL.deletingPathExtension().appendingPathExtension("lock").path
        let descriptor = open(lockPath, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: lockPath])
        }
        defer { close(descriptor) }
        while flock(descriptor, LOCK_EX) != 0 {
            guard errno == EINTR else {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: lockPath])
            }
        }
        defer { flock(descriptor, LOCK_UN) }
        return try body()
    }

    private func prepareDirectory() throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    private func write(_ data: Data) throws {
        try data.write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
