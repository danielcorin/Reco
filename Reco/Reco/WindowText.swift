import ApplicationServices
import CoreGraphics
import Foundation
import RecoCore

/// Reads the visible text around a focused field, nearest first: the field's
/// siblings, then its parent's siblings, and so on up to the window. A label
/// beside a web form field or the last messages above a chat input come before
/// a sidebar or toolbar, so a budget that cuts the walk short keeps what is
/// most likely related to what the user is about to say.
///
/// Only text inside the window and inside every enclosing scroll area counts,
/// so a long page's off-screen content is skipped. Password fields are never
/// read. Read-only: it never sets an attribute, so it can't change focus or
/// switch on an app's accessibility modes.
nonisolated enum WindowText {
    struct Limits {
        var characters = 5000
        /// Chromium pages run about 0.1 ms per element, AppKit windows about
        /// 0.7 ms, so time and characters usually end the walk first.
        var nodes = 3000
        var duration: Duration = .milliseconds(200)
    }

    struct Result {
        var segments: [ContextReport.Segment]
        var ancestors: [String]
        var nodesVisited: Int
        var elapsed: Duration
        var stoppedBy: String
    }

    static let messagingTimeout: Float = 0.1

    static let textEntryRoles: Set<String> = [
        kAXTextAreaRole as String, kAXTextFieldRole as String, kAXComboBoxRole as String,
    ]

    /// - Parameters:
    ///   - focused: the field being dictated into, or nil to read the window whole.
    ///   - window: the field's window.
    static func read(around focused: AXUIElement?, in window: AXUIElement, limits: Limits = Limits()) -> Result {
        var walk = Walk(limits: limits, windowFrame: frame(of: window))

        guard let focused else {
            walk.visit(window, ring: 0, clip: walk.windowFrame)
            return walk.result(ancestors: [])
        }

        // The path from the field up to the window. A text field's own text is
        // read separately (around the cursor), so its subtree is skipped.
        var path = [focused]
        var current = focused
        while path.count < 64, !CFEqual(current, window), let parent = element(kAXParentAttribute, of: current) {
            path.append(parent)
            current = parent
        }
        let ancestorRoles = path.map { role(of: $0) }
        let ancestors = ancestorRoles.dropFirst().map { $0 ?? "?" }

        // What each ancestor can show: the window, narrowed by every scroll
        // area from the window down to it.
        var clips = [CGRect?](repeating: nil, count: path.count)
        var clip = walk.windowFrame
        for level in stride(from: path.count - 1, through: 0, by: -1) {
            if ancestorRoles[level] == (kAXScrollAreaRole as String), let frame = frame(of: path[level]) {
                clip = clip.map { $0.intersection(frame) } ?? frame
            }
            clips[level] = clip
        }

        // Focus on something that isn't a text field (a web page, a list) means
        // its contents are the nearest context: read them first.
        if let focusedRole = ancestorRoles.first ?? nil, !textEntryRoles.contains(focusedRole) {
            walk.visit(focused, ring: 0, clip: clips[0])
        }

        for ring in 1..<max(path.count, 1) {
            let parent = path[ring]
            let child = path[ring - 1]
            let children = elements(kAXChildrenAttribute, of: parent)
            let index = children.firstIndex { CFEqual($0, child) }
            let clip = clips[ring]
            for sibling in ContextOrder.nearestFirst(count: children.count, from: index) {
                if walk.isDone { break }
                walk.visit(children[sibling], ring: ring, clip: clip, backward: index.map { sibling < $0 } ?? false)
            }
            if walk.isDone { break }
        }
        return walk.result(ancestors: ancestors)
    }

    private struct Walk {
        let limits: Limits
        let windowFrame: CGRect?
        let started = ContinuousClock.now
        var segments: [ContextReport.Segment] = []
        var seen: Set<String> = []
        var characters = 0
        var nodes = 0
        var stoppedBy: String?

        init(limits: Limits, windowFrame: CGRect?) {
            self.limits = limits
            self.windowFrame = windowFrame
        }

        var isDone: Bool { stoppedBy != nil }

        mutating func checkLimits() {
            guard stoppedBy == nil else { return }
            if characters >= limits.characters {
                stoppedBy = "characters"
            } else if nodes >= limits.nodes {
                stoppedBy = "nodes"
            } else if ContinuousClock.now - started >= limits.duration {
                stoppedBy = "time"
            }
        }

        /// Depth first. `backward` reads last child first, for content before
        /// the field: in a chat, the newest messages sit just above the input,
        /// so a budget that runs out drops the oldest ones.
        mutating func visit(_ root: AXUIElement, ring: Int, clip: CGRect?, backward: Bool = false) {
            var stack: [(AXUIElement, CGRect?)] = [(root, clip)]
            while let (element, clip) = stack.popLast() {
                checkLimits()
                if isDone { return }
                nodes += 1
                AXUIElementSetMessagingTimeout(element, WindowText.messagingTimeout)

                let info = WindowText.info(of: element)
                if info.subrole == (kAXSecureTextFieldSubrole as String) { continue }
                if let frame = info.frame {
                    if frame.width <= 0 || frame.height <= 0 { continue }
                    if let clip, !clip.intersects(frame) { continue }
                }
                let role = info.role ?? "?"
                if Self.skippedRoles.contains(role) { continue }

                switch WindowText.text(of: element, role: role, info: info) {
                case .text(let text):
                    add(text, role: role, ring: ring)
                    continue
                case .textThenChildren(let text):
                    if let text { add(text, role: role, ring: ring) }
                case .children:
                    break
                }

                var childClip = clip
                if role == (kAXScrollAreaRole as String), let frame = info.frame {
                    childClip = clip.map { $0.intersection(frame) } ?? frame
                }
                let children = WindowText.elements(kAXChildrenAttribute, of: element)
                // The stack pops the last pushed child first.
                for child in backward ? children : children.reversed() { stack.append((child, childClip)) }
            }
        }

        mutating func add(_ text: String, role: String, ring: Int) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { return }
            let room = limits.characters - characters
            guard room > 0 else { return }
            let kept = trimmed.count > room ? String(trimmed.prefix(room)) : trimmed
            segments.append(ContextReport.Segment(ring: ring, role: role, text: kept))
            characters += kept.count
        }

        func result(ancestors: [String]) -> Result {
            Result(
                segments: segments,
                ancestors: ancestors,
                nodesVisited: nodes,
                elapsed: ContinuousClock.now - started,
                stoppedBy: stoppedBy ?? "finished"
            )
        }

        /// Menus hold commands rather than content, and an off-screen menu's
        /// items still report frames.
        static let skippedRoles: Set<String> = [
            kAXMenuBarRole as String, kAXMenuRole as String, kAXMenuItemRole as String,
        ]
    }

    // MARK: - Reading one element

    private enum Content {
        /// The element's text stands for its whole subtree.
        case text(String)
        /// A label, if any, and then the children carry the content.
        case textThenChildren(String?)
        case children
    }

    private struct Info {
        var role: String?
        var subrole: String?
        var title: String?
        var description: String?
        var frame: CGRect?
    }

    private static let infoAttributes = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute,
        kAXPositionAttribute, kAXSizeAttribute,
    ] as CFArray

    /// One round trip for everything but the value and children, which can be
    /// large and are fetched only where they are needed.
    private static func info(of element: AXUIElement) -> Info {
        var values: CFArray?
        guard
            AXUIElementCopyMultipleAttributeValues(
                element, infoAttributes, AXCopyMultipleAttributeOptions(rawValue: 0), &values
            ) == .success,
            let array = values as? [CFTypeRef], array.count == 6
        else { return Info() }
        var info = Info(
            role: array[0] as? String,
            subrole: array[1] as? String,
            title: array[2] as? String,
            description: array[3] as? String
        )
        var origin = CGPoint.zero
        var size = CGSize.zero
        if CFGetTypeID(array[4]) == AXValueGetTypeID(), CFGetTypeID(array[5]) == AXValueGetTypeID(),
            AXValueGetValue(array[4] as! AXValue, .cgPoint, &origin),
            AXValueGetValue(array[5] as! AXValue, .cgSize, &size)
        {
            info.frame = CGRect(origin: origin, size: size)
        }
        return info
    }

    private static func text(of element: AXUIElement, role: String, info: Info) -> Content {
        switch role {
        case kAXStaticTextRole as String:
            let value = string(kAXValueAttribute, of: element)
            return .text(nonEmpty(value) ?? nonEmpty(info.title) ?? nonEmpty(info.description) ?? "")
        case kAXTextAreaRole as String, kAXTextFieldRole as String, kAXComboBoxRole as String:
            return .text(visibleText(of: element) ?? "")
        case kAXButtonRole as String, kAXMenuButtonRole as String, kAXPopUpButtonRole as String,
            kAXCheckBoxRole as String, kAXRadioButtonRole as String:
            return .text(nonEmpty(info.title) ?? nonEmpty(info.description) ?? "")
        case "AXHeading", "AXLink", kAXCellRole as String:
            // Web headings and links usually hold their words in static text
            // children; a title, when there is one, is the same words.
            if let title = nonEmpty(info.title) { return .text(title) }
            return .children
        case kAXImageRole as String:
            return .text("")
        default:
            return .children
        }
    }

    /// A text view's visible characters, so a long document isn't copied whole.
    private static func visibleText(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXVisibleCharacterRangeAttribute as CFString, &value) == .success,
            let value, CFGetTypeID(value) == AXValueGetTypeID()
        {
            var range = CFRange()
            if AXValueGetValue(value as! AXValue, .cfRange, &range), range.length > 0,
                let rangeValue = AXValueCreate(.cfRange, &range)
            {
                var text: CFTypeRef?
                if AXUIElementCopyParameterizedAttributeValue(
                    element, kAXStringForRangeParameterizedAttribute as CFString, rangeValue, &text
                ) == .success, let text = text as? String {
                    return text
                }
            }
        }
        return string(kAXValueAttribute, of: element).map { String($0.prefix(2000)) }
    }

    // MARK: - Attributes

    /// Every element under `root` with its role, frame, and child count, for
    /// `reco context --tree`: shows what an app exposes before any filtering.
    static func dump(_ root: AXUIElement, maxNodes: Int = 400) -> [String] {
        var lines: [String] = []
        var stack: [(AXUIElement, Int)] = [(root, 0)]
        while let (element, depth) = stack.popLast(), lines.count < maxNodes {
            AXUIElementSetMessagingTimeout(element, messagingTimeout)
            let info = info(of: element)
            let children = elements(kAXChildrenAttribute, of: element)
            let frame = info.frame.map {
                "\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))x\(Int($0.height))"
            }
            let label = [info.title, info.description].compactMap { $0 }.first { !$0.isEmpty }
            lines.append(
                String(repeating: "  ", count: depth)
                    + [info.role ?? "?", info.subrole, frame ?? "no frame", "\(children.count) children", label]
                    .compactMap { $0 }.joined(separator: " · "))
            for child in children.reversed() { stack.append((child, depth + 1)) }
        }
        return lines
    }

    static func role(of element: AXUIElement) -> String? {
        string(kAXRoleAttribute, of: element)
    }

    static func string(_ attribute: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    static func element(_ attribute: String, of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
            let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    static func elements(_ attribute: String, of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
            let array = value as? [AnyObject]
        else { return [] }
        return array.compactMap { item in
            CFGetTypeID(item) == AXUIElementGetTypeID() ? (item as! AXUIElement) : nil
        }
    }

    static func frame(of element: AXUIElement) -> CGRect? {
        var position: CFTypeRef?
        var size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
            AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
            let position, let size,
            CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
            AXValueGetValue(size as! AXValue, .cgSize, &extent)
        else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }
}
