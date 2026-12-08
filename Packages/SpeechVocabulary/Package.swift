// swift-tools-version: 6.2
import PackageDescription

/// The speech vocabulary every app that transcribes speech shares: the word list in
/// `~/.config/speech/vocabulary.toml` and its store, learning heard spellings from a user's
/// corrections, and applying them to finished text. How an engine is biased toward the words
/// (rescoring, a prompt) stays in each app.
let package = Package(
    name: "SpeechVocabulary",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "SpeechVocabulary", targets: ["SpeechVocabulary"]),
    ],
    dependencies: [
        .package(url: "https://github.com/mattt/swift-toml.git", exact: "2.0.0"),
    ],
    targets: [
        .target(name: "SpeechVocabulary", dependencies: [.product(name: "TOML", package: "swift-toml")]),
        .testTarget(name: "SpeechVocabularyTests", dependencies: ["SpeechVocabulary"]),
    ],
    swiftLanguageModes: [.v5]
)
