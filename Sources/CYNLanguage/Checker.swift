import Foundation

/// Static semantic analysis: scopes, constants, unknown names/types, control-flow placement.
public final class Checker {
    public var knownGlobals: Set<String>
    public var knownTypes: Set<String>
    /// Members every host-provided base class exposes (for implicit `self` access checks).
    public var hostClassMembers: [String: Set<String>] = [:]
    var diags: [Diagnostic] = []
    var scopes: [[String: Bool]] = []   // name -> mutable
    var file = "<input>"
    var inLoop = 0, inFunc = 0
    public var classMembers: [String: Set<String>] = [:]
    public var classSupers: [String: String] = [:]
    var currentClass: String?

    public static let defaultGlobals: Set<String> = [
        "print", "str", "int", "float", "type", "len", "abs", "floor", "ceil", "round", "sqrt", "max", "min",
        "clamp", "instanceOf", "assert", "Math", "Events",
    ]
    public static let defaultTypes: Set<String> = ["Int", "Float", "Bool", "String", "Array", "Dict", "Any", "Func", "Function", "Void", "Null"]

    public init(globals: Set<String> = [], types: Set<String> = []) {
        knownGlobals = Checker.defaultGlobals.union(globals)
        knownTypes = Checker.defaultTypes.union(types)
    }

    public func check(_ p: Program) -> [Diagnostic] {
        file = p.file; diags = []; scopes = [[:]]
        for s in p.statements {
            if case .classDecl(let c) = s.kind {
                classMembers[c.name] = Set(c.fields.map(\.name) + c.methods.map(\.name))
                if let sup = c.superName { classSupers[c.name] = sup }
                knownTypes.insert(c.name); knownGlobals.insert(c.name)
            }
            if case .funcDecl(let f) = s.kind { scopes[0][f.name] = false }
        }
        for s in p.statements { stmt(s) }
        return diags
    }

    func report(_ sev: Severity = .error, _ code: String, _ msg: String, _ l: Int, _ c: Int) {
        diags.append(Diagnostic(sev, code: code, message: msg, file: file, line: l, column: c))
    }
    func resolve(_ n: String) -> Bool? { for s in scopes.reversed() { if let m = s[n] { return m } }; return nil }
    func memberOfSelf(_ n: String) -> Bool {
        var c = currentClass
        while let k = c {
            if classMembers[k]?.contains(n) == true { return true }
            if hostClassMembers[k]?.contains(n) == true { return true }
            c = classSupers[k]
        }
        return false
    }
    func typeKnown(_ t: TypeRef) -> Bool { knownTypes.contains(t.name) || t.name.contains(".") }
    func checkType(_ t: TypeRef?, _ l: Int) {
        guard let t = t else { return }
        if !typeKnown(t) { report(.error, "S010", "Tipo desconocido: \(t.name)", l, 1) }
        for a in t.args { checkType(a, l) }
    }
    func declare(_ n: String, mutable: Bool, _ l: Int, _ c: Int) {
        if scopes[scopes.count - 1][n] != nil && scopes.count > 1 { report(.warning, "S020", "'\(n)' ya está declarado en este ámbito", l, c) }
        scopes[scopes.count - 1][n] = mutable
    }
    func scoped(_ body: () -> Void) { scopes.append([:]); body(); scopes.removeLast() }
    func block(_ b: [Stmt]) {
        scoped {
            for s in b { if case .funcDecl(let f) = s.kind { scopes[scopes.count - 1][f.name] = false } }
            for s in b { stmt(s) }
        }
    }

    func function(_ f: FuncDecl) {
        checkType(f.ret, f.line)
        inFunc += 1; let savedLoop = inLoop; inLoop = 0
        scoped {
            for p in f.params { checkType(p.type, p.line); if let d = p.defaultValue { expr(d) }; scopes[scopes.count - 1][p.name] = true }
            for s in f.body { if case .funcDecl(let g) = s.kind { scopes[scopes.count - 1][g.name] = false } }
            for s in f.body { stmt(s) }
            if let r = f.ret, r.name != "Void", !alwaysReturns(f.body) {
                report(.warning, "S030", "La función '\(f.name)' declara retorno \(r.text) pero no todos los caminos retornan", f.line, 1)
            }
        }
        inFunc -= 1; inLoop = savedLoop
    }
    func alwaysReturns(_ b: [Stmt]) -> Bool {
        for s in b {
            switch s.kind {
            case .ret, .throwS: return true
            case .ifS(_, let t, let e): if let e = e, alwaysReturns(t) && alwaysReturns(e) { return true }
            case .tryS(let body, _, let cb, let fb):
                if let fb = fb, alwaysReturns(fb) { return true }
                if alwaysReturns(body) && (cb.map(alwaysReturns) ?? true) { return true }
            default: break
            }
        }
        return false
    }

    func stmt(_ s: Stmt) {
        switch s.kind {
        case .expr(let e): expr(e)
        case .varDecl(let n, let t, let v, let m):
            checkType(t, s.line)
            if let v = v { expr(v); literalTypeCheck(v, t, s) }
            declare(n, mutable: m, s.line, s.column)
        case .block(let b): block(b)
        case .ifS(let c, let t, let e): expr(c); block(t); if let e = e { block(e) }
        case .whileS(let c, let b): expr(c); inLoop += 1; block(b); inLoop -= 1
        case .forIn(let n, let it, let b):
            expr(it); inLoop += 1
            scoped { scopes[scopes.count - 1][n] = true; block(b) }
            inLoop -= 1
        case .ret(let e):
            if inFunc == 0 { report(.error, "S040", "'return' fuera de una función", s.line, s.column) }
            if let e = e { expr(e) }
        case .brk, .cont:
            if inLoop == 0 { report(.error, "S041", "'break'/'continue' fuera de un bucle", s.line, s.column) }
        case .funcDecl(let f): function(f)
        case .classDecl(let c): classDecl(c)
        case .importS: break
        case .tryS(let b, let n, let cb, let fb):
            block(b)
            if let cb = cb { scoped { if let n = n { scopes[scopes.count - 1][n] = true }; block(cb) } }
            if let fb = fb { block(fb) }
        case .throwS(let e): expr(e)
        case .emit(_, let args): args.forEach { expr($0) }
        case .onS(_, let ps, let body):
            inFunc += 1
            scoped { for p in ps { scopes[scopes.count - 1][p.name] = true }; block(body) }
            inFunc -= 1
        }
    }

    func literalTypeCheck(_ v: Expr, _ t: TypeRef?, _ s: Stmt) {
        guard let t = t else { return }
        var actual: String?
        switch v.kind {
        case .int: actual = "Int"; case .float: actual = "Float"; case .string: actual = "String"
        case .bool: actual = "Bool"; case .array: actual = "Array"; case .dict: actual = "Dict"
        case .null: if !t.optional && t.name != "Any" { report(.error, "S050", "null no es válido para el tipo \(t.text)", v.line, v.column) }; return
        default: return
        }
        guard let a = actual, t.name != "Any", Checker.defaultTypes.contains(t.name) else { return }
        if a != t.name && !(a == "Int" && t.name == "Float") {
            report(.error, "S051", "Se esperaba \(t.text) pero el valor es \(a)", v.line, v.column)
        }
    }

    func classDecl(_ c: ClassDecl) {
        if let sup = c.superName, !knownTypes.contains(sup) { report(.error, "S060", "Clase base desconocida: \(sup)", c.line, 1) }
        if c.superName == c.name { report(.error, "S061", "Una clase no puede heredar de sí misma", c.line, 1) }
        var seen = Set<String>()
        for f in c.fields {
            if !seen.insert(f.name).inserted { report(.error, "S062", "Campo duplicado '\(f.name)' en \(c.name)", f.line, 1) }
            checkType(f.type, f.line)
        }
        var seenM = Set<String>()
        for m in c.methods where !seenM.insert(m.name).inserted { report(.error, "S063", "Método duplicado '\(m.name)' en \(c.name)", m.line, 1) }
        let saved = currentClass; currentClass = c.name
        for f in c.fields { if let v = f.value { expr(v) } }
        for m in c.methods { function(m) }
        currentClass = saved
    }

    func expr(_ e: Expr) {
        switch e.kind {
        case .int, .float, .string, .bool, .null, .interp: break
        case .selfRef: if currentClass == nil { report(.error, "S070", "'self' solo es válido dentro de una clase", e.line, e.column) }
        case .superRef: if currentClass == nil { report(.error, "S070", "'super' solo es válido dentro de una clase", e.line, e.column) }
        case .ident(let n):
            if resolve(n) == nil && !knownGlobals.contains(n) && !memberOfSelf(n) {
                report(.error, "S001", "Variable no definida: '\(n)'", e.line, e.column)
            }
        case .array(let a): a.forEach { expr($0) }
        case .dict(let p): p.forEach { expr($0.0); expr($0.1) }
        case .unary(_, let x): expr(x)
        case .binary(_, let a, let b), .logical(_, let a, let b), .range(let a, let b): expr(a); expr(b)
        case .assign(let t, _, let v):
            expr(v)
            if case .ident(let n) = t.kind {
                if let m = resolve(n) { if !m { report(.error, "S002", "No se puede reasignar la constante '\(n)'", t.line, t.column) } }
                else if !memberOfSelf(n) && !knownGlobals.contains(n) { report(.error, "S001", "Variable no definida: '\(n)'", t.line, t.column) }
            } else { expr(t) }
        case .call(let c, let a): expr(c); a.forEach { expr($0) }
        case .member(let t, _): if case .superRef = t.kind { return }; expr(t)
        case .index(let a, let b): expr(a); expr(b)
        case .new(let n, let a):
            if !knownTypes.contains(n) { report(.error, "S010", "Clase desconocida: \(n)", e.line, e.column) }
            a.forEach { expr($0) }
        case .lambda(let ps, let body):
            inFunc += 1; let sl = inLoop; inLoop = 0
            scoped { for p in ps { scopes[scopes.count - 1][p.name] = true }; block(body) }
            inFunc -= 1; inLoop = sl
        }
    }
}
