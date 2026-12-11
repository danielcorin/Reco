import ApplicationServices

/// Electron apps build the accessibility tree of their web content only when
/// an assistive app sets `AXManualAccessibility` on them; until then a read of
/// their windows finds no page. Chromium browsers (Helium) reject that
/// attribute but build the tree on demand once a client reads the window, and
/// `AXEnhancedUserInterface`, the flag VoiceOver sets, isn't used: Helium
/// doesn't implement it, and it slows window managers in apps that do.
nonisolated enum WebAccessibility {
    static let attribute = "AXManualAccessibility" as CFString

    static func enable(in app: AXUIElement) -> AXError {
        AXUIElementSetAttributeValue(app, attribute, kCFBooleanTrue)
    }
}
