import Foundation

public enum CYN {
    public static let languageVersion = "0.1.0"

    /// Parse + semantic check. Returns diagnostics (empty array = clean).
    public static func check(source: String, file: String = "<input>", globals: Set<String> = [], types: Set<String> = [],
                             hostMembers: [String: Set<String>] = [:]) -> [Diagnostic] {
        do {
            let p = try Parser.parse(source: source, file: file)
            var c = Checker(globals: globals, types: types)
            c.hostClassMembers = hostMembers
            return c.check(p)
        } catch let e as CYNError { return [e.diagnostic] }
        catch { return [Diagnostic(code: "X000", message: "\(error)", file: file, line: 0, column: 0)] }
    }

    /// Run a script with a fresh interpreter. `output` receives print() lines.
    @discardableResult
    public static func run(source: String, file: String = "<input>", output: @escaping (String) -> Void = { print($0) }) throws -> Interpreter {
        let program = try Parser.parse(source: source, file: file)
        let diags = { () -> [Diagnostic] in Checker().check(program) }().filter { $0.severity == .error }
        if let d = diags.first { throw CYNError(d) }
        let it = Interpreter(); it.output = output
        do { try it.run(program) }
        catch let t as ThrownValue {
            throw CYNError(Diagnostic(code: "R200", message: "Error no capturado: \(t.value.display())", file: file, line: t.line, column: 1))
        }
        return it
    }
}
