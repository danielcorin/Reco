import AppKit
import ApplicationServices
import RecoCore

/// Answers `reco context`: what Reco can read around an app's focused field,
/// and which words that text would add to dictation. It reads the app's own
/// focus, so it works on a background app without bringing it forward.
enum ContextInspector {
    static func inspect(_ request: ContextRequest, vocabulary: PersonalVocabulary) async throws -> ContextReport {
        guard AXIsProcessTrusted() else {
            throw RecordingCommandError("Reco needs Accessibility access to read other apps.")
        }
        let app = try runningApp(matching: request.target)
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, 0.5)

        var web: String?
        if request.enableWeb {
            let result = WebAccessibility.enable(in: appElement)
            web = result == .success ? "enabled" : "not supported (AXError \(result.rawValue))"
            // Electron builds the page tree after the switch, not during it.
            if result == .success { try? await Task.sleep(for: .seconds(1)) }
        }

        let focused = WindowText.element(kAXFocusedUIElementAttribute, of: appElement)
        guard
            let window = focused.flatMap({ WindowText.element(kAXWindowAttribute, of: $0) })
                ?? WindowText.element(kAXFocusedWindowAttribute, of: appElement)
                ?? WindowText.element(kAXMainWindowAttribute, of: appElement)
                // A hidden app, or one on another Space, has no focused window.
                ?? WindowText.elements(kAXWindowsAttribute, of: appElement).first
        else {
            throw RecordingCommandError(
                "\(app.localizedName ?? "The app") has no window Reco can read.")
        }
        // A focused window (no field inside it) means "read the window whole".
        let field = focused.flatMap { CFEqual($0, window) ? nil : $0 }
        let fieldText = field.flatMap { FocusedText.capture(from: $0, includeTitle: true) }
        let windowTitle = WindowText.string(kAXTitleAttribute, of: window)

        let walked = await Task.detached(priority: .userInitiated) {
            WindowText.read(around: field, in: window)
        }.value
        let tree = request.includeTree ? await Task.detached { WindowText.dump(window) }.value : nil

        let fieldNearby = NearbyTerms.field(fieldText, title: windowTitle)
        let fieldTerms = nearbyTerms(fieldNearby, vocabulary: vocabulary)
        let windowTerms = nearbyTerms(NearbyTerms.window(walked, excluding: fieldNearby), vocabulary: vocabulary)

        let components = walked.elapsed.components
        var report = ContextReport(
            app: app.localizedName ?? "pid \(app.processIdentifier)",
            bundleID: app.bundleIdentifier,
            pid: app.processIdentifier,
            windowTitle: windowTitle,
            focusedRole: focused.flatMap { WindowText.role(of: $0) },
            ancestors: walked.ancestors,
            fieldBefore: fieldText?.context.before,
            fieldAfter: fieldText?.context.after,
            segments: walked.segments,
            nodesVisited: walked.nodesVisited,
            milliseconds: Int(components.seconds * 1000 + components.attoseconds / 1_000_000_000_000_000),
            stoppedBy: walked.stoppedBy,
            fieldTerms: fieldTerms,
            windowTerms: windowTerms,
            web: web
        )
        report.tree = tree
        return report
    }

    /// The terms dictation would keep from `nearby`, after it drops ordinary
    /// words and words already in the vocabulary (with their own spellings).
    private static func nearbyTerms(_ nearby: [String], vocabulary: PersonalVocabulary) -> [String] {
        vocabulary.boostTerms(nearby: nearby).filter { $0.origin == .nearbyText }.map(\.text)
    }

    /// "" is the frontmost app; otherwise a pid, a bundle ID, or an app name.
    private static func runningApp(matching target: String) throws -> NSRunningApplication {
        let trimmed = target.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            guard let app = NSWorkspace.shared.frontmostApplication else {
                throw RecordingCommandError("No app is frontmost.")
            }
            return app
        }
        if let pid = pid_t(trimmed) {
            guard let app = NSRunningApplication(processIdentifier: pid) else {
                throw RecordingCommandError("No running app has pid \(pid).")
            }
            return app
        }
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        if let app = apps.first(where: { $0.bundleIdentifier?.caseInsensitiveCompare(trimmed) == .orderedSame })
            ?? apps.first(where: { $0.localizedName?.caseInsensitiveCompare(trimmed) == .orderedSame })
        {
            return app
        }
        throw RecordingCommandError("No running app is named '\(trimmed)'.")
    }
}

/// The words dictation listens for from the text around the cursor and in the
/// rest of the window. Shared by dictation and `reco context`, so the report
/// shows exactly what dictation would use.
enum NearbyTerms {
    /// At most this many words come from the window, after those from the field.
    static let windowLimit = 20

    static func field(_ focused: FocusedText?, title: String?) -> [String] {
        ContextTerms.extract(
            before: focused?.context.before ?? "",
            after: focused?.context.after ?? "",
            title: title,
            isOrdinaryWord: PersonalVocabulary.isOrdinaryWord
        )
    }

    /// Window words, nearest the field first, leaving out `known` ones.
    static func window(_ walked: WindowText.Result, excluding known: [String]) -> [String] {
        let seen = Set(known.map { $0.lowercased() })
        let candidates = ContextTerms.extract(
            before: "",
            after: walked.segments.map(\.text).joined(separator: "\n"),
            limit: windowLimit + known.count,
            isOrdinaryWord: PersonalVocabulary.isOrdinaryWord
        )
        return Array(candidates.filter { !seen.contains($0.lowercased()) }.prefix(windowLimit))
    }
}
