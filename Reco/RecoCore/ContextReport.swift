import Foundation

/// `reco context`'s question: which app to read, and whether to first ask a
/// Chromium-family app to expose its web pages.
public struct ContextRequest: Codable, Sendable, Equatable {
    /// A pid, bundle ID, or app name; "" for the frontmost app.
    public var target: String
    public var enableWeb: Bool
    /// Include the window's raw element tree in the report.
    public var includeTree: Bool

    public init(target: String, enableWeb: Bool = false, includeTree: Bool = false) {
        self.target = target
        self.enableWeb = enableWeb
        self.includeTree = includeTree
    }
}

/// What Reco can read around the focused field of an app, from `reco context`.
/// A diagnostic: it shows which text and words dictation could draw on in that
/// app, and how long reading them takes. Nothing in it is stored.
public struct ContextReport: Codable, Sendable {
    /// One run of text found in the window, outside the focused field.
    public struct Segment: Codable, Sendable, Equatable {
        /// How many levels above the focused field the walk was when it found
        /// this text: 1 is a sibling of the field, 2 a sibling of its parent.
        /// 0 is inside the focused element when it isn't a text field (a web
        /// page), or the whole window when nothing in it has focus.
        public var ring: Int
        public var role: String
        public var text: String

        public init(ring: Int, role: String, text: String) {
            self.ring = ring
            self.role = role
            self.text = text
        }
    }

    public var app: String
    public var bundleID: String?
    public var pid: Int32
    public var windowTitle: String?
    /// The focused element's role, or nil when the app reports no focus.
    public var focusedRole: String?
    /// Roles from the focused element's parent up to the window.
    public var ancestors: [String]
    /// The text dictation reads today: around the cursor in the focused field.
    public var fieldBefore: String?
    public var fieldAfter: String?
    public var segments: [Segment]
    public var nodesVisited: Int
    public var milliseconds: Int
    /// "finished", or the limit that ended the walk: "characters", "nodes", "time".
    public var stoppedBy: String
    /// Words dictation listens for today, from the field and the window title.
    public var fieldTerms: [String]
    /// Words the window text would add.
    public var windowTerms: [String]
    /// The result of asking the app to expose its web pages, when asked:
    /// "enabled", or why it couldn't be.
    public var web: String?
    /// The window's elements before any filtering, when asked for.
    public var tree: [String]?

    public init(
        app: String,
        bundleID: String?,
        pid: Int32,
        windowTitle: String?,
        focusedRole: String?,
        ancestors: [String],
        fieldBefore: String?,
        fieldAfter: String?,
        segments: [Segment],
        nodesVisited: Int,
        milliseconds: Int,
        stoppedBy: String,
        fieldTerms: [String],
        windowTerms: [String],
        web: String? = nil
    ) {
        self.web = web
        self.app = app
        self.bundleID = bundleID
        self.pid = pid
        self.windowTitle = windowTitle
        self.focusedRole = focusedRole
        self.ancestors = ancestors
        self.fieldBefore = fieldBefore
        self.fieldAfter = fieldAfter
        self.segments = segments
        self.nodesVisited = nodesVisited
        self.milliseconds = milliseconds
        self.stoppedBy = stoppedBy
        self.fieldTerms = fieldTerms
        self.windowTerms = windowTerms
    }
}

public enum ContextOrder {
    /// Indices of a parent's children other than `index`, nearest to it first;
    /// at equal distance the earlier child comes first, since the text before a
    /// field (a label, the previous message) usually says more than what follows.
    /// When `index` is nil (the child wasn't found among its parent's children),
    /// all children in order.
    public static func nearestFirst(count: Int, from index: Int?) -> [Int] {
        guard let index, (0..<count).contains(index) else { return Array(0..<count) }
        var result: [Int] = []
        result.reserveCapacity(count - 1)
        for distance in 1..<max(count, 1) {
            if index - distance >= 0 { result.append(index - distance) }
            if index + distance < count { result.append(index + distance) }
        }
        return result
    }
}
