import Foundation

public struct Parser {
    var toks: [Token]; var p = 0; let file: String
    public init(tokens: [Token], file: String = "<input>") { toks = tokens; self.file = file }

    public static func parse(source: String, file: String = "<input>") throws -> Program {
        var lx = Lexer(source: source, file: file)
        var ps = Parser(tokens: try lx.tokenize(), file: file)
        return try ps.parseProgram()
    }

    var cur: Token { toks[p] }
    func err(_ msg: String, _ t: Token? = nil, code: String = "P001") -> CYNError {
        let t = t ?? cur
        return CYNError(Diagnostic(code: code, message: msg, file: file, line: t.line, column: t.column))
    }
    mutating func next() -> Token { let t = toks[p]; if p < toks.count - 1 { p += 1 }; return t }
    func isOp(_ s: String) -> Bool { if case .op(let o) = cur.kind { return o == s }; return false }
    func isKw(_ s: String) -> Bool { if case .keyword(let o) = cur.kind { return o == s }; return false }
    mutating func eatOp(_ s: String) -> Bool { if isOp(s) { _ = next(); return true }; return false }
    mutating func eatKw(_ s: String) -> Bool { if isKw(s) { _ = next(); return true }; return false }
    mutating func expectOp(_ s: String) throws { guard eatOp(s) else { throw err("Se esperaba '\(s)' pero se encontró \(describe(cur))") } }
    mutating func expectKw(_ s: String) throws { guard eatKw(s) else { throw err("Se esperaba '\(s)'") } }
    func describe(_ t: Token) -> String {
        switch t.kind {
        case .eof: return "fin de archivo"
        case .ident(let s): return "'\(s)'"
        case .keyword(let s): return "'\(s)'"
        case .op(let s): return "'\(s)'"
        case .int(let v): return "\(v)"
        case .float(let v): return "\(v)"
        case .string(let s): return "\"\(s)\""
        }
    }
    mutating func ident() throws -> String {
        if case .ident(let s) = cur.kind { _ = next(); return s }
        throw err("Se esperaba un identificador pero se encontró \(describe(cur))")
    }
    /// Identifiers that may also be used as member names even if keywords (e.g. obj.on)
    mutating func memberName() throws -> String {
        switch cur.kind {
        case .ident(let s), .keyword(let s): _ = next(); return s
        default: throw err("Se esperaba un nombre de miembro")
        }
    }

    public mutating func parseProgram() throws -> Program {
        var out: [Stmt] = []
        while cur.kind != .eof { out.append(try statement()) ; _ = eatOp(";") }
        return Program(statements: out, file: file)
    }

    mutating func block() throws -> [Stmt] {
        try expectOp("{")
        var out: [Stmt] = []
        while !isOp("}") {
            if cur.kind == .eof { throw err("Falta '}' para cerrar el bloque", code: "P002") }
            out.append(try statement()); _ = eatOp(";")
        }
        try expectOp("}")
        return out
    }

    mutating func typeRef() throws -> TypeRef {
        var name = try ident()
        while isOp("."), case .ident = toks[p + 1].kind { _ = next(); name += "." + (try ident()) }
        var args: [TypeRef] = []
        if isOp("<") {
            _ = next()
            repeat { args.append(try typeRef()) } while eatOp(",")
            try expectOp(">")
        }
        let opt = eatOp("?")
        return TypeRef(name: name, optional: opt, args: args)
    }

    mutating func params() throws -> [Param] {
        try expectOp("(")
        var ps: [Param] = []
        if !isOp(")") {
            repeat {
                let l = cur.line
                let n = try ident()
                var t: TypeRef? = nil
                if eatOp(":") { t = try typeRef() }
                var d: Expr? = nil
                if eatOp("=") { d = try expression() }
                ps.append(Param(name: n, type: t, defaultValue: d, line: l))
            } while eatOp(",")
        }
        try expectOp(")")
        return ps
    }

    mutating func funcDecl(isStatic: Bool = false, isPrivate: Bool = false) throws -> FuncDecl {
        let l = cur.line
        try expectKw("func")
        let name = try ident()
        let ps = try params()
        var r: TypeRef? = nil
        if eatOp("->") { r = try typeRef() }
        let body = try block()
        return FuncDecl(name: name, params: ps, ret: r, body: body, isStatic: isStatic, isPrivate: isPrivate, line: l)
    }

    mutating func statement() throws -> Stmt {
        let t = cur
        func S(_ k: Stmt.Kind) -> Stmt { Stmt(k, t.line, t.column) }
        if case .keyword(let k) = t.kind {
            switch k {
            case "import":
                _ = next(); var path = [try ident()]
                while eatOp(".") { path.append(try memberName()) }
                return S(.importS(path))
            case "var", "let", "const":
                _ = next()
                let n = try ident()
                var ty: TypeRef? = nil
                if eatOp(":") { ty = try typeRef() }
                var v: Expr? = nil
                if eatOp("=") { v = try expression() }
                if k != "var" && v == nil { throw err("'\(k)' requiere un valor inicial", t, code: "P003") }
                return S(.varDecl(name: n, type: ty, value: v, mutable: k == "var"))
            case "func":
                if case .ident = toks[p + 1].kind { return S(.funcDecl(try funcDecl())) }
            case "class": return S(.classDecl(try classDecl()))
            case "if": return S(try ifStmt())
            case "while":
                _ = next(); let c = try expression(); return S(.whileS(c, try block()))
            case "for":
                _ = next(); let n = try ident(); try expectKw("in"); let it = try expression()
                return S(.forIn(n, it, try block()))
            case "return":
                _ = next()
                if isOp("}") || cur.newlineBefore || cur.kind == .eof || isOp(";") { return S(.ret(nil)) }
                return S(.ret(try expression()))
            case "break": _ = next(); return S(.brk)
            case "continue": _ = next(); return S(.cont)
            case "throw": _ = next(); return S(.throwS(try expression()))
            case "try":
                _ = next(); let b = try block(); var name: String? = nil; var cb: [Stmt] = []; var fb: [Stmt]? = nil
                if eatKw("catch") {
                    if eatOp("(") { name = try ident(); try expectOp(")") } else if case .ident(let n) = cur.kind { _ = next(); name = n }
                    cb = try block()
                }
                if eatKw("finally") { fb = try block() }
                if name == nil && cb.isEmpty && fb == nil { throw err("'try' requiere 'catch' o 'finally'", t, code: "P004") }
                return S(.tryS(b, name, cb, fb))
            case "emit":
                _ = next(); let n = try memberName(); var args: [Expr] = []
                if eatOp("(") { args = try arguments() }
                return S(.emit(n, args))
            case "on":
                _ = next(); let n = try memberName(); let ps = try params(); return S(.onS(n, ps, try block()))
            default: break
            }
        }
        if isOp("{") { return S(.block(try block())) }
        return S(.expr(try expression()))
    }

    mutating func ifStmt() throws -> Stmt.Kind {
        try expectKw("if")
        let c = try expression(); let th = try block(); var el: [Stmt]? = nil
        if eatKw("else") {
            if isKw("if") { let t = cur; el = [Stmt(try ifStmt(), t.line, t.column)] } else { el = try block() }
        }
        return .ifS(c, th, el)
    }

    mutating func classDecl() throws -> ClassDecl {
        let l = cur.line
        try expectKw("class")
        let name = try ident()
        var sup: String? = nil
        if eatKw("extends") { sup = try typeRef().name }
        try expectOp("{")
        var fields: [FieldDecl] = [], methods: [FuncDecl] = []
        while !isOp("}") {
            if cur.kind == .eof { throw err("Falta '}' para cerrar la clase \(name)", code: "P002") }
            var priv = false, stat = false
            while true { if eatKw("private") { priv = true } else if eatKw("static") { stat = true } else { break } }
            if isKw("func") { methods.append(try funcDecl(isStatic: stat, isPrivate: priv)) }
            else if isKw("var") || isKw("let") || isKw("const") {
                let m = isKw("var"); let fl = cur.line; _ = next()
                let n = try ident(); var ty: TypeRef? = nil; var v: Expr? = nil
                if eatOp(":") { ty = try typeRef() }
                if eatOp("=") { v = try expression() }
                fields.append(FieldDecl(name: n, type: ty, value: v, mutable: m, isPrivate: priv, line: fl))
            } else { throw err("Dentro de una clase solo se permiten 'var', 'let' y 'func', se encontró \(describe(cur))") }
            _ = eatOp(";")
        }
        try expectOp("}")
        return ClassDecl(name: name, superName: sup, fields: fields, methods: methods, line: l)
    }

    // MARK: expressions
    mutating func expression() throws -> Expr { try assignment() }

    mutating func assignment() throws -> Expr {
        let lhs = try nullish()
        if case .op(let o) = cur.kind, ["=", "+=", "-=", "*=", "/=", "%="].contains(o) {
            let t = next()
            switch lhs.kind {
            case .ident, .member, .index: break
            default: throw err("Destino de asignación inválido", t, code: "P005")
            }
            let rhs = try assignment()
            return Expr(.assign(lhs, o, rhs), t.line, t.column)
        }
        return lhs
    }

    mutating func nullish() throws -> Expr {
        var l = try orExpr()
        while isOp("??") { let t = next(); l = Expr(.logical("??", l, try orExpr()), t.line, t.column) }
        return l
    }
    mutating func orExpr() throws -> Expr {
        var l = try andExpr()
        while isOp("||") || isKw("or") { let t = next(); l = Expr(.logical("||", l, try andExpr()), t.line, t.column) }
        return l
    }
    mutating func andExpr() throws -> Expr {
        var l = try equality()
        while isOp("&&") || isKw("and") { let t = next(); l = Expr(.logical("&&", l, try equality()), t.line, t.column) }
        return l
    }
    mutating func equality() throws -> Expr {
        var l = try comparison()
        while isOp("==") || isOp("!=") { let t = next(); guard case .op(let o) = t.kind else { fatalError() }; l = Expr(.binary(o, l, try comparison()), t.line, t.column) }
        return l
    }
    mutating func comparison() throws -> Expr {
        var l = try rangeExpr()
        while ["<", ">", "<=", ">="].contains(where: isOp) { let t = next(); guard case .op(let o) = t.kind else { fatalError() }; l = Expr(.binary(o, l, try rangeExpr()), t.line, t.column) }
        return l
    }
    mutating func rangeExpr() throws -> Expr {
        let l = try term()
        if isOp("..") { let t = next(); return Expr(.range(l, try term()), t.line, t.column) }
        return l
    }
    mutating func term() throws -> Expr {
        var l = try factor()
        while isOp("+") || isOp("-") { let t = next(); guard case .op(let o) = t.kind else { fatalError() }; l = Expr(.binary(o, l, try factor()), t.line, t.column) }
        return l
    }
    mutating func factor() throws -> Expr {
        var l = try unary()
        while isOp("*") || isOp("/") || isOp("%") { let t = next(); guard case .op(let o) = t.kind else { fatalError() }; l = Expr(.binary(o, l, try unary()), t.line, t.column) }
        return l
    }
    mutating func unary() throws -> Expr {
        if isOp("-") || isOp("!") || isKw("not") {
            let t = next(); let o: String
            if case .op(let s) = t.kind { o = s } else { o = "!" }
            return Expr(.unary(o, try unary()), t.line, t.column)
        }
        return try postfix()
    }
    mutating func arguments() throws -> [Expr] {
        var a: [Expr] = []
        if !isOp(")") { repeat { a.append(try expression()) } while eatOp(",") }
        try expectOp(")")
        return a
    }
    mutating func postfix() throws -> Expr {
        var e = try primary()
        while true {
            if isOp("(") && !cur.newlineBefore { let t = next(); e = Expr(.call(e, try arguments()), t.line, t.column) }
            else if isOp("[") && !cur.newlineBefore { let t = next(); let i = try expression(); try expectOp("]"); e = Expr(.index(e, i), t.line, t.column) }
            else if isOp(".") { let t = next(); e = Expr(.member(e, try memberName()), t.line, t.column) }
            else { return e }
        }
    }
    mutating func primary() throws -> Expr {
        let t = next()
        func E(_ k: Expr.Kind) -> Expr { Expr(k, t.line, t.column) }
        switch t.kind {
        case .int(let v): return E(.int(v))
        case .float(let v): return E(.float(v))
        case .string(let s): return E(.string(s))
        case .ident(let s): return E(.ident(s))
        case .keyword(let k):
            switch k {
            case "true": return E(.bool(true))
            case "false": return E(.bool(false))
            case "null": return E(.null)
            case "self": return E(.selfRef)
            case "super": return E(.superRef)
            case "new":
                var n = try ident()
                while eatOp(".") { n += "." + (try ident()) }
                try expectOp("(")
                return E(.new(n, try arguments()))
            case "func":
                let ps = try params()
                if eatOp("->") { _ = try typeRef() }
                return E(.lambda(ps, try block()))
            default: break
            }
        case .op("("):
            let e = try expression(); try expectOp(")"); return e
        case .op("["):
            var items: [Expr] = []
            if !isOp("]") { repeat { if isOp("]") { break }; items.append(try expression()) } while eatOp(",") }
            try expectOp("]")
            return E(.array(items))
        case .op("{"):
            var pairs: [(Expr, Expr)] = []
            if !isOp("}") {
                repeat {
                    if isOp("}") { break }
                    let k = try expression(); try expectOp(":"); pairs.append((k, try expression()))
                } while eatOp(",")
            }
            try expectOp("}")
            return E(.dict(pairs))
        default: break
        }
        throw err("Expresión inesperada: \(describe(t))", t)
    }
}
