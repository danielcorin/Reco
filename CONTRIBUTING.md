# Contributing

Thanks for helping improve Reco.

1. Open an issue before starting a large behavioral or architectural change.
2. Keep the app focused: local dictation, a global shortcut, and a minimal menu bar interface.
3. Do not commit Apple Team IDs, provisioning profiles, signing certificates, model weights, recordings, archives, or build output.
4. The app is in the `Reco/` folder. From there, run `scripts/format-swift.sh` to format all tracked Swift files with Apple's Xcode-provided `swift-format`.
5. Run `scripts/verify.sh` from `Reco/` before opening a pull request. It checks formatting, builds the Reco scheme with signing disabled, and runs the unit tests.
6. Describe permission, privacy, model, or dependency-license changes explicitly in the pull request.

Unless stated otherwise, contributions submitted to this project are licensed under Apache-2.0, the repository's license.
