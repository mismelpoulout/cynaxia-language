import XCTest
@testable import CYNLanguage

/// Ejecuta la suite de conformidad independiente de Swift (`conformance/tests`) contra esta implementación.
/// Cada `x.cyn` tiene `x.out` (salida estándar esperada) y/o `x.err` (primer error esperado: `CODIGO [LINEA]`).
final class ConformanceTests: XCTestCase {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("conformance/tests")

    /// Misma lógica que `CYN.run`, con un límite de pasos menor para que las pruebas de bucle infinito terminen pronto en debug.
    func run(_ source: String, file: String) -> (output: String, error: Diagnostic?) {
        var out = ""
        do {
            let program = try Parser.parse(source: source, file: file)
            if let d = Checker().check(program).first(where: { $0.severity == .error }) { return ("", d) }
            let it = Interpreter(); it.output = { out += $0 + "\n" }
            it.limits.maxSteps = 2_000_000
            do { try it.run(program) }
            catch let t as ThrownValue { return (out, Diagnostic(code: "R200", message: "Error no capturado: \(t.value.display())", file: file, line: t.line, column: 1)) }
            return (out, nil)
        } catch let e as CYNError { return (out, e.diagnostic) }
        catch { return (out, Diagnostic(code: "X000", message: "\(error)", file: file, line: 0, column: 0)) }
    }

    func testConformanceSuite() throws {
        let fm = FileManager.default
        guard let en = fm.enumerator(at: Self.root, includingPropertiesForKeys: nil) else { return XCTFail("No se encuentra \(Self.root.path)") }
        var count = 0
        for case let url as URL in en where url.pathExtension == "cyn" {
            count += 1
            let base = url.deletingPathExtension()
            let name = url.path.replacingOccurrences(of: Self.root.path + "/", with: "")
            let src = try String(contentsOf: url, encoding: .utf8)
            let wantOut = (try? String(contentsOf: base.appendingPathExtension("out"), encoding: .utf8)) ?? ""
            let r = run(src, file: url.lastPathComponent)
            XCTAssertEqual(r.output, wantOut, "\(name): salida distinta")
            if let err = try? String(contentsOf: base.appendingPathExtension("err"), encoding: .utf8) {
                let parts = err.split(whereSeparator: \.isWhitespace).map(String.init)
                XCTAssertEqual(r.error?.code, parts.first, "\(name): se esperaba el error \(parts.first ?? "?") y fue \(r.error?.code ?? "ninguno")")
                if parts.count > 1, let line = Int(parts[1]) { XCTAssertEqual(r.error?.line, line, "\(name): línea del error") }
            } else {
                XCTAssertNil(r.error, "\(name): error inesperado \(r.error?.text ?? "")")
            }
        }
        XCTAssertGreaterThan(count, 50, "la suite parece incompleta")
    }
}
