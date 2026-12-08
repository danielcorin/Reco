import Foundation
import SpeechVocabulary

/// Reco kept its vocabulary in `$XDG_CONFIG_HOME/reco/vocabulary.toml` before
/// the word list became shared. The app and the CLI each move it into the
/// shared file on first use; afterward the old path is gone and never read.
public enum VocabularyMigration {
    public static func legacyFileURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        AppConfigurationStore.defaultFileURL(environment: environment, homeDirectory: homeDirectory)
            .deletingLastPathComponent()
            .appendingPathComponent("vocabulary.toml")
    }

    /// Merges Reco's old file into `store` and deletes it. Returns whether
    /// there was one.
    @discardableResult
    public static func run(into store: VocabularyStore = VocabularyStore()) throws -> Bool {
        try store.absorb(legacyFileURL())
    }
}
