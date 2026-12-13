import Foundation

public enum Severity: String, Codable, Sendable { case error, warning, note }

public struct Diagnostic: Codable, Sendable, Equatable {
    public var severity: Severity
    public var code: String
    public var message: String
    public var file: String
    public var line: Int
    public var column: Int
    public init(_ severity: Severity = .error, code: String, message: String, file: String = "<input>", line: Int, column: Int) {
        self.severity = severity; self.code = code; self.message = message
        self.file = file; self.line = line; self.column = column
    }
    public var text: String { "\(file):\(line):\(column): \(severity.rawValue)[\(code)]: \(message)" }
}

public struct CYNError: Error, Sendable {
    public var diagnostic: Diagnostic
    public init(_ d: Diagnostic) { diagnostic = d }
}

public func diagnosticsJSON(_ ds: [Diagnostic]) -> String {
    let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    return (try? String(data: enc.encode(ds), encoding: .utf8)) ?? "[]"
}
