import Foundation
import RecoCore

/// Asks the running app (which holds the Accessibility permission) what it can
/// read around an app's focused field.
func runContextCommand(arguments: [String], json: Bool) throws {
    var target = ""
    var enableWeb = false
    var includeTree = false
    var remaining = arguments[...]
    while let argument = remaining.popFirst() {
        switch argument {
        case "--app":
            guard let value = remaining.popFirst(), !value.isEmpty else {
                throw UsageError("context --app requires a pid, bundle ID, or app name")
            }
            target = value
        case "--web":
            enableWeb = true
        case "--tree":
            includeTree = true
        default:
            throw UsageError("unknown context option '\(argument)'")
        }
    }

    let connection = try RecordingConnection.connect()
    defer { connection.disconnect() }
    connection.setReadTimeout(seconds: 15)
    try connection.send("context")
    try connection.send(ContextRequest(target: target, enableWeb: enableWeb, includeTree: includeTree))
    guard let reply = try connection.receive(RecordingReply.self) else {
        throw RecordingCommandError("Reco disconnected before replying.")
    }
    guard reply.event == .completed, let report = reply.context else {
        throw RecordingCommandError(reply.message ?? "Reco did not return a context report.")
    }
    if json {
        try writeJSON(report)
    } else {
        print(format(report))
    }
}

private func format(_ report: ContextReport) -> String {
    var lines: [String] = []
    lines.append("\(report.app) (\(report.bundleID ?? "no bundle ID"), pid \(report.pid))")
    lines.append("Window: \(report.windowTitle ?? "untitled")")
    lines.append("Focused: \(report.focusedRole ?? "nothing")")
    if let web = report.web { lines.append("Web pages: \(web)") }
    if !report.ancestors.isEmpty {
        lines.append("Ancestors: \(report.ancestors.joined(separator: " > "))")
    }
    lines.append("")
    if report.fieldBefore != nil || report.fieldAfter != nil {
        lines.append("Field, before the cursor: \(quoted(report.fieldBefore ?? ""))")
        lines.append("Field, after the cursor:  \(quoted(report.fieldAfter ?? ""))")
    } else {
        lines.append("Field: not readable")
    }
    lines.append("Terms from the field and title: \(list(report.fieldTerms))")
    lines.append("")
    let characters = report.segments.reduce(0) { $0 + $1.text.count }
    lines.append(
        "Window text: \(report.segments.count) runs, \(characters) characters, \(report.nodesVisited) elements, "
            + "\(report.milliseconds) ms, stopped: \(report.stoppedBy)")
    lines.append("Terms the window would add: \(list(report.windowTerms))")
    var ring = -1
    for segment in report.segments {
        if segment.ring != ring {
            ring = segment.ring
            lines.append(ring == 0 ? "-- inside the focused element" : "-- ring \(ring)")
        }
        let text = segment.text.replacingOccurrences(of: "\n", with: " ⏎ ")
        lines.append("  [\(segment.role)] \(text.count > 160 ? String(text.prefix(160)) + "…" : text)")
    }
    if let tree = report.tree {
        lines.append("")
        lines.append("Element tree (\(tree.count) elements):")
        lines += tree
    }
    return lines.joined(separator: "\n")
}

private func quoted(_ text: String) -> String {
    let flat = text.replacingOccurrences(of: "\n", with: " ⏎ ")
    return "\"\(flat.count > 200 ? "…" + String(flat.suffix(200)) : flat)\""
}

private func list(_ terms: [String]) -> String {
    terms.isEmpty ? "none" : terms.joined(separator: ", ")
}
