import XCTest
@testable import CYNLanguage

final class LanguageTests: XCTestCase {
    func run(_ src: String) throws -> [String] {
        var out: [String] = []
        try CYN.run(source: src, output: { out.append($0) })
        return out
    }
    func fails(_ src: String, code: String, file: StaticString = #filePath, line: UInt = #line) {
        do { _ = try run(src); XCTFail("Se esperaba error \(code)", file: file, line: line) }
        catch let e as CYNError { XCTAssertEqual(e.diagnostic.code, code, e.diagnostic.text, file: file, line: line) }
        catch { XCTFail("\(error)", file: file, line: line) }
    }

    // Lexer
    func testLexerTokens() throws {
        var lx = Lexer(source: "var x = 3.5 // c\n\"a\\n\" >= 2")
        let t = try lx.tokenize().map(\.kind)
        XCTAssertEqual(t, [.keyword("var"), .ident("x"), .op("="), .float(3.5), .string("a\n"), .op(">="), .int(2), .eof])
    }
    func testLexerErrors() {
        var a = Lexer(source: "\"abc"); XCTAssertThrowsError(try a.tokenize())
        var b = Lexer(source: "@"); XCTAssertThrowsError(try b.tokenize())
        var c = Lexer(source: "/* x"); XCTAssertThrowsError(try c.tokenize())
    }

    // Expressions & statements
    func testArithmeticAndPrecedence() throws {
        XCTAssertEqual(try run("print(1 + 2 * 3)\nprint((1 + 2) * 3)\nprint(7 / 2)\nprint(7.0 / 2)\nprint(7 % 3)\nprint(-2 + 5)"), ["7", "9", "3", "3.5", "1", "3"])
    }
    func testStringsAndConcat() throws {
        XCTAssertEqual(try run("let n = 3\nprint(\"HP: \" + n)\nprint(\"abc\".upper())\nprint(\"a,b\".split(\",\"))\nprint(\"hello\".length)"), ["HP: 3", "ABC", "[\"a\", \"b\"]", "5"])
    }
    func testControlFlow() throws {
        let src = """
        var s = 0
        for i in 0..5 { if i == 3 { continue }; s += i }
        var k = 0
        while true { k += 1; if k >= 4 { break } }
        print(s)
        print(k)
        if s > 100 { print("big") } else if s > 5 { print("mid") } else { print("small") }
        """
        XCTAssertEqual(try run(src), ["7", "4", "mid"])
    }
    func testFunctionsRecursionDefaults() throws {
        let src = """
        func fib(n: Int) -> Int { if n < 2 { return n }; return fib(n - 1) + fib(n - 2) }
        func greet(name: String, g: String = "Hola") { print(g + " " + name) }
        print(fib(15))
        greet("Ana")
        greet("Ana", "Hey")
        """
        XCTAssertEqual(try run(src), ["610", "Hola Ana", "Hey Ana"])
    }
    func testClosuresAndCollections() throws {
        let src = """
        func counter() { var c = 0; return func() { c += 1; return c } }
        let f = counter()
        f(); f()
        print(f())
        let a = [3, 1, 2]
        print(a.map(func(x) { return x * 2 }))
        print(a.sort())
        let d = {"a": 1, "b": 2}
        d["c"] = 3
        print(d.keys())
        print(d["b"])
        print(len(d))
        """
        XCTAssertEqual(try run(src), ["3", "[6, 2, 4]", "[1, 2, 3]", "[\"a\", \"b\", \"c\"]", "2", "3"])
    }

    // Classes
    func testClassesInheritancePolymorphism() throws {
        let src = """
        class Animal {
            var name: String = "x"
            private var secret: Int = 7
            func init(name: String) { self.name = name }
            func speak() -> String { return "..." }
            func describe() -> String { return name + " says " + speak() }
            func reveal() { return secret }
        }
        class Dog extends Animal {
            func speak() -> String { return "Guau" }
            func describe() { return "Dog: " + super.describe() }
        }
        let a = new Animal("Gato")
        let d = new Dog("Rex")
        print(a.describe())
        print(d.describe())
        print(instanceOf(d, Animal))
        print(instanceOf(a, Dog))
        print(d.reveal())
        """
        XCTAssertEqual(try run(src), ["Gato says ...", "Dog: Rex says Guau", "true", "false", "7"])
    }
    func testPrivateAccessDenied() {
        fails("class A { private var s: Int = 1 }\nlet a = new A()\nprint(a.s)", code: "R005")
    }
    func testStaticMethod() throws {
        XCTAssertEqual(try run("class M { static func twice(x: Int) { return x * 2 } }\nprint(M.twice(4))"), ["8"])
    }
    func testImplicitFieldAssignment() throws {
        let src = "class C { var n: Int = 0\n func inc() { n += 1; return n } }\nlet c = new C()\nc.inc()\nprint(c.inc())"
        XCTAssertEqual(try run(src), ["2"])
    }

    // Errors
    func testTryCatchThrow() throws {
        let src = """
        func risky(x) { if x < 0 { throw "negativo" }; return x }
        try { risky(-1) } catch e { print("caught " + e) } finally { print("fin") }
        try { print(1 / 0) } catch (e) { print(e) }
        """
        XCTAssertEqual(try run(src), ["caught negativo", "fin", "División por cero"])
    }
    func testUncaughtThrow() { fails("throw \"boom\"", code: "R200") }

    // Types
    func testRuntimeTypeChecks() {
        fails("var x: Int = 1\nx = \"a\"", code: "R030")
        fails("func f(a: Int) {}\nf(\"s\")", code: "R030")
        fails("func f() -> Int { return \"s\" }\nf()", code: "R030")
    }
    func testIntToFloatCoercion() throws {
        XCTAssertEqual(try run("var f: Float = 3\nprint(f)\nvar o: Int? = null\nprint(o)"), ["3.0", "null"])
    }

    // Safety limits
    func testInfiniteLoopLimited() {
        var out: [String] = []
        let p = try! Parser.parse(source: "while true { }")
        let it = Interpreter(); it.limits.maxSteps = 100_000; it.output = { out.append($0) }
        XCTAssertThrowsError(try it.run(p)) { XCTAssertEqual(($0 as? CYNError)?.diagnostic.code, "R900") }
    }
    func testStringDoublingIsCapped() {   // memory-exhaustion guard: was 1.5 GB before maxString existed
        fails("var s = \"aaaaaaaaaaaaaaaa\"\nvar i = 0\nwhile i < 40 { s = s + s\n i = i + 1 }", code: "R904")
    }
    func testArrayConcatIsCapped() {
        fails("var a = [1,2,3]\nvar i = 0\nwhile i < 40 { a = a + a\n i = i + 1 }", code: "R903")
    }
    func testRecursionLimited() { fails("func f() { return f() }\nf()", code: "R902") }
    func testImportUnknownModule() { fails("import nope.mod", code: "R060") }
    func testBuiltinImport() throws { XCTAssertEqual(try run("import cyn.math\nprint(Math.sqrt(16))"), ["4.0"]) }

    // Checker
    func testCheckerFindsErrors() {
        func codes(_ s: String) -> [String] { CYN.check(source: s).map(\.code) }
        XCTAssertEqual(codes("print(y)"), ["S001"])
        XCTAssertEqual(codes("let a = 1\na = 2"), ["S002"])
        XCTAssertEqual(codes("break"), ["S041"])
        XCTAssertEqual(codes("return 1"), ["S040"])
        XCTAssertEqual(codes("var x: Foo = 1"), ["S010"])
        XCTAssertEqual(codes("var x: Int = \"s\""), ["S051"])
        XCTAssertTrue(codes("class A extends B {}").contains("S060"))
        XCTAssertEqual(codes("func f() -> Int { print(1) }"), ["S030"])
    }
    func testCheckerClean() {
        XCTAssertTrue(CYN.check(source: "class A { var n: Int = 0\n func f() { n = 1 } }\nlet a = new A()\na.f()").isEmpty)
    }
    func testParseErrorHasPosition() {
        let d = CYN.check(source: "func f( {")
        XCTAssertEqual(d.count, 1); XCTAssertEqual(d[0].line, 1)
    }

    // Formatter
    func testFormatterIdempotent() {
        let src = "class A {\nfunc f() {\nif true {\nprint(\"{\")\n}\n}\n}\n\n\n\nlet x = 1   \n"
        let once = CYNFormatter.format(src)
        XCTAssertEqual(CYNFormatter.format(once), once)
        XCTAssertTrue(once.contains("        if true {\n            print(\"{\")\n        }\n"))
        XCTAssertFalse(once.contains("\n\n\n"))
    }

    func testDiagnosticsJSON() throws {
        let j = diagnosticsJSON(CYN.check(source: "print(y)", file: "a.cyn"))
        XCTAssertTrue(j.contains("\"code\" : \"S001\"") && j.contains("a.cyn"))
    }
    func testEventsAndOn() throws {
        XCTAssertEqual(try run("on hit(n) { print(\"hit \" + n) }\nemit hit(3)\nEvents.on(\"x\", func(a) { print(a) })\nEvents.emit(\"x\", 9)"), ["hit 3", "9"])
    }
    func testDeterministicRandom() throws {
        let a = try run("Math.seed(5)\nprint(Math.randomInt(1, 100))"), b = try run("Math.seed(5)\nprint(Math.randomInt(1, 100))")
        XCTAssertEqual(a, b)
    }
}
