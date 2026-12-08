# Reco agent guide

Menu bar push-to-talk transcription: hold a global shortcut, record the mic and/or system audio, transcribe
locally with Parakeet TDT 0.6B v3 (FluidAudio, Core ML), and insert the text into the active app. `README.md` and
`CONTRIBUTING.md` at the repository root cover setup, build, and release. Reco predates the `new-macos-app`
conventions: it commits an Xcode-made `.xcodeproj` (no `project.yml`). `scripts/verify.sh` is the gate (formatting,
unsigned build, unit tests); `scripts/publish-release.sh` wraps the shared `../tools/publish-release.sh`.

## Text insertion
- Insertion is insert-then-verify over Accessibility with a paste fallback, so any failure misread as such double
  pastes. Ghostty-based terminals (cmux, Ghostty) accept AXSelectedText insertion but expose the rendered screen as
  AXValue, so their bundle IDs go straight to clipboard plus ⌘V (`pasteOnlyBundleIDs` in `DictationCoordinator.swift`).
  Extend that list if another app double pastes.
- Context reads use short per-element AX timeouts (0.15 s; 0.5 s for the system-wide focus lookup), but the insert
  itself must use the default timeout: a short timeout on a late insert reports failure and the fallback doubles the text.

## Context-aware dictation
- Reads up to 300 characters around the cursor to fix casing, spacing, and trailing punctuation
  (`RecoCore/TranscriptFormatter.swift`), boosts words with FluidAudio CTC rescoring (Parakeet CTC 110M, shared model
  cache) from the shared `~/.config/speech/vocabulary.toml` (`Packages/SpeechVocabulary`) plus names near the cursor, and learns `heard` spellings from edits to
  the last insertion (in memory only; skips swaps between ordinary dictionary words like their/there).
- Keep FluidAudio's acoustic "spotter rescue" off: with nearby-text terms it replaced whole phrases with words never
  said, and a wrong word in the draft became a nearby term and was injected again.
- Similarity floor 0.8 (0.9 for nearby-text terms, which also skip dictionary words); a real dictionary word is
  replaced only via a `heard` spelling. At FluidAudio's default 0.5, "Puerto Rico" became "Puerto Reco".
- No LLM correction pass (latency); fixes apply optimistically and the menu's Vocabulary section can stop any of them.

## Usage stats
Per-day transcription and word counts in `$XDG_DATA_HOME/reco/stats.json` (default `~/.local/share/reco/stats.json`),
never transcript text. The app is the only writer and rereads before each update; `reco stats` reads the file directly.
The menu charts one metric at a time (no dual-axis chart). Shared menu sizes live in `Reco/RecoStyle.swift`.
