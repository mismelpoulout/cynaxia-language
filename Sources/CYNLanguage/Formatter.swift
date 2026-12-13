import Foundation

/// Canonical formatter: 4-space indent by brace depth, trimmed trailing space, collapsed blank lines.
/// Token-aware: braces inside strings and comments are ignored.
public enum CYNFormatter {
    public static func format(_ source: String) -> String {
        var out: [String] = []
        var depth = 0
        var inBlock = false
        var blank = 0
        for raw in source.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { blank += 1; if blank <= 1 && !out.isEmpty { out.append("") }; continue }
            blank = 0
            var opens = 0, closes = 0, leadingCloses = 0
            var inStr = false, esc = false
            let chars = Array(line)
            var idx = 0, seenCode = false
            if inBlock { if let r = line.range(of: "*/") { inBlock = false; _ = r } ; out.append(String(repeating: " ", count: depth * 4 + 1) + line); continue }
            while idx < chars.count {
                let ch = chars[idx]
                if inStr { if esc { esc = false } else if ch == "\\" { esc = true } else if ch == "\"" { inStr = false } }
                else if ch == "\"" { inStr = true; seenCode = true }
                else if ch == "/" && idx + 1 < chars.count && chars[idx + 1] == "/" { break }
                else if ch == "#" { break }
                else if ch == "/" && idx + 1 < chars.count && chars[idx + 1] == "*" {
                    if !line.dropFirst(idx + 2).contains("*/") { inBlock = true }; break
                }
                else if ch == "{" || ch == "(" || ch == "[" { opens += 1; seenCode = true }
                else if ch == "}" || ch == ")" || ch == "]" { closes += 1; if !seenCode || (opens == 0 && leadingCloses == closes - 1) { leadingCloses += 1 }; seenCode = true }
                else if !ch.isWhitespace { seenCode = true }
                idx += 1
            }
            let d = max(0, depth - leadingCloses)
            out.append(String(repeating: " ", count: d * 4) + line)
            depth = max(0, depth + opens - closes)
        }
        while out.last == "" { out.removeLast() }
        return out.joined(separator: "\n") + "\n"
    }
}
