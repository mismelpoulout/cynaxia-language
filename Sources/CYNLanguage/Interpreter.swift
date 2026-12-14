import Foundation

enum Flow { case normal, ret(Value), brk, cont }
public struct ThrownValue: Error { public var value: Value; public var line: Int }

public struct Limits: Sendable {
    public var maxSteps: Int = 50_000_000
    public var maxCallDepth: Int = 200
    public var maxSeconds: Double = 30
    public var maxArray: Int = 5_000_000
    /// Maximum length (UTF-8 bytes) of any string a script builds; stops memory exhaustion by repeated doubling.
    public var maxString: Int = 10_000_000
    public init() {}
}

public final class Interpreter {
    public let globals = Env(parent: nil)
    public var output: (String) -> Void = { print($0) }
    public var limits = Limits()
    public var file = "<input>"
    /// Module names the host accepts in `import` (e.g. "engine.physics").
    public var builtinModules: Set<String> = ["cyn.core", "cyn.math", "cyn.collections", "cyn.events", "cyn.time"]
    /// Loads user modules (`import scripts.player`). Return nil if not found.
    public var moduleLoader: (([String]) throws -> Program?)?
    var loadedModules: Set<String> = []
    public var classes: [String: ClassDef] = [:]
    var handlers: [String: [Callable]] = [:]
    public func clearHandlers() { handlers.removeAll() }
    public func declareClass(_ d: ClassDecl) throws { try declareClass(d, globals) }
    public func execStatement(_ s: Stmt) throws { _ = try exec(s, globals) }
    public func setFile(_ f: String) { file = f }
    var steps = 0, depth = 0
    var deadline = Date.distantFuture
    var rng = SplitMix(seed: 0x9E3779B97F4A7C15)

    public init() { installStdlib() }

    // MARK: public API
    public func resetBudget() { steps = 0; depth = 0; deadline = Date().addingTimeInterval(limits.maxSeconds) }

    public func run(_ program: Program) throws {
        resetBudget()
        let prevFile = file; file = program.file; defer { file = prevFile }
        try hoist(program.statements, env: globals)
        for s in program.statements {
            if case .brk = try exec(s, globals) { throw rtErr(s.line, s.column, "R010", "'break' fuera de un bucle") }
        }
    }

    public func defineGlobal(_ n: String, _ v: Value) { globals.define(n, v, mutable: false) }
    public func defineNative(_ n: String, _ fn: @escaping (Interpreter, [Value]) throws -> Value) {
        globals.define(n, .function(Callable(.native(name: n, fn: fn))), mutable: false)
    }
    public func registerClass(_ c: ClassDef) { classes[c.name] = c; globals.define(c.name, .cls(c), mutable: false) }
    public func global(_ n: String) -> Value? { globals.vars[n]?.value }

    public func emit(_ name: String, _ args: [Value]) throws {
        for h in handlers[name] ?? [] { _ = try call(.function(h), args) }
    }
    public func randomSeed(_ s: UInt64) { rng = SplitMix(seed: s) }

    public func instantiate(_ cls: ClassDef, args: [Value] = [], line: Int = 0, host: AnyObject? = nil) throws -> Instance {
        let inst = Instance(cls: cls); inst.host = host
        let chain = cls.chain()
        for k in chain {
            let fenv = Env(parent: globals); fenv.selfObj = inst; fenv.owner = k
            for f in k.fields {
                let v = try f.value.map { try eval($0, fenv) } ?? .null
                if let t = f.type { inst.fieldTypes[f.name] = t }
                if !f.mutable { inst.immutable.insert(f.name) }
                inst.fields[f.name] = try coerce(v, f.type, ctx: "campo '\(f.name)'", line: f.line)
            }
            k.onCreate?(inst)
        }
        if let initM = cls.findMethod("init") {
            _ = try callCallable(initM, args: args, boundSelf: inst, line: line)
        } else if !args.isEmpty && cls.chain().allSatisfy({ $0.onCreate == nil }) {
            throw rtErr(line, 0, "R020", "La clase \(cls.name) no define 'init' y recibió \(args.count) argumentos")
        }
        return inst
    }

    // MARK: errors
    func rtErr(_ l: Int, _ c: Int, _ code: String, _ m: String) -> CYNError {
        CYNError(Diagnostic(code: code, message: m, file: file, line: l, column: c))
    }
    @inline(__always) func tick(_ l: Int, _ c: Int) throws {
        steps += 1
        if steps > limits.maxSteps { throw rtErr(l, c, "R900", "Límite de ejecución excedido (\(limits.maxSteps) pasos): posible bucle infinito") }
        if steps & 0x3FFF == 0 && Date() > deadline { throw rtErr(l, c, "R901", "Límite de tiempo excedido (\(limits.maxSeconds)s)") }
    }

    // MARK: types
    func typeMatches(_ v: Value, _ t: TypeRef) -> Bool {
        if case .null = v { return t.optional || t.name == "Any" || t.name == "Null" }
        switch t.name {
        case "Any": return true
        case "Int": if case .int = v { return true }; return false
        case "Float": switch v { case .int, .float: return true; default: return false }
        case "Bool": if case .bool = v { return true }; return false
        case "String": if case .string = v { return true }; return false
        case "Array": if case .array = v { return true }; return false
        case "Dict": if case .dict = v { return true }; return false
        case "Func", "Function": if case .function = v { return true }; return false
        case "Void": return false
        default:
            if case .object(let o) = v, let c = classes[t.name] { return o.cls.isSubclass(of: c) }
            if case .native(let n) = v { return n.typeName == t.name || classes[t.name] == nil }
            if case .object = v { return classes[t.name] == nil }
            return classes[t.name] == nil
        }
    }
    func coerce(_ v: Value, _ t: TypeRef?, ctx: String, line: Int) throws -> Value {
        guard let t = t else { return v }
        if !typeMatches(v, t) { throw rtErr(line, 0, "R030", "Tipo incorrecto en \(ctx): se esperaba \(t.text) y se recibió \(v.typeName)") }
        if t.name == "Float", case .int(let i) = v { return .float(Double(i)) }
        return v
    }

    // MARK: lookup
    func lookup(_ name: String, _ env: Env, _ l: Int, _ c: Int) throws -> Value {
        var e: Env? = env
        while let k = e {
            if let b = k.vars[name] { return b.value }
            if let s = k.selfObj, let v = try selfMember(s, name, owner: k.owner) { return v }
            e = k.parent
        }
        throw rtErr(l, c, "R001", "Variable no definida: '\(name)'")
    }
    func selfMember(_ s: Instance, _ name: String, owner: ClassDef?) throws -> Value? {
        if let v = s.fields[name] { return v }
        if let m = s.cls.findMethod(name) { return .function(Callable(m.impl, boundSelf: s)) }
        if let n = s.cls.findNative(name) { return .function(Callable(.native(name: name, fn: { i, a in try n(i, s, a) }))) }
        var c: ClassDef? = s.cls
        while let k = c { if let v = k.getHook?(s, name) { return v }; c = k.superclass }
        return nil
    }
    func assignVar(_ name: String, _ v: Value, _ env: Env, _ l: Int, _ c: Int) throws {
        var e: Env? = env
        while let k = e {
            if var b = k.vars[name] {
                guard b.mutable else { throw rtErr(l, c, "R002", "No se puede reasignar la constante '\(name)'") }
                b.value = try coerce(v, b.type, ctx: "variable '\(name)'", line: l); k.vars[name] = b; return
            }
            if let s = k.selfObj, s.fields[name] != nil || hasSetHook(s, name) { try setField(s, name, v, l, c); return }
            e = k.parent
        }
        throw rtErr(l, c, "R001", "Variable no definida: '\(name)'")
    }
    func hasSetHook(_ s: Instance, _ n: String) -> Bool {
        var c: ClassDef? = s.cls
        while let k = c { if k.getHook?(s, n) != nil { return true }; c = k.superclass }
        return false
    }
    func setField(_ o: Instance, _ name: String, _ v: Value, _ l: Int, _ c: Int) throws {
        if o.immutable.contains(name) { throw rtErr(l, c, "R002", "El campo '\(name)' es inmutable") }
        if o.fields[name] == nil {
            var k: ClassDef? = o.cls
            while let kk = k { if kk.setHook?(o, name, v) == true { return }; k = kk.superclass }
            throw rtErr(l, c, "R004", "\(o.cls.name) no tiene el campo '\(name)'")
        }
        o.fields[name] = try coerce(v, o.fieldTypes[name], ctx: "campo '\(name)'", line: l)
    }

    // MARK: statements
    func hoist(_ stmts: [Stmt], env: Env) throws {
        for s in stmts {
            if case .classDecl(let d) = s.kind { try declareClass(d, env) }
        }
        for s in stmts {
            if case .funcDecl(let f) = s.kind {
                env.define(f.name, .function(Callable(.user(name: f.name, params: f.params, ret: f.ret, body: f.body, env: env, owner: nil))), mutable: false)
            }
        }
    }
    func declareClass(_ d: ClassDecl, _ env: Env) throws {
        if classes[d.name] != nil && globals.vars[d.name] != nil { throw rtErr(d.line, 0, "R040", "Clase ya definida: \(d.name)") }
        var sup: ClassDef? = nil
        if let sn = d.superName {
            guard let s = classes[sn] else { throw rtErr(d.line, 0, "R041", "Clase base desconocida: \(sn)") }
            sup = s
        }
        let c = ClassDef(name: d.name, superclass: sup)
        c.fields = d.fields
        for f in d.fields where f.isPrivate { c.privateNames.insert(f.name) }
        for m in d.methods {
            let call = Callable(.user(name: m.name, params: m.params, ret: m.ret, body: m.body, env: globals, owner: c))
            if m.isStatic { c.statics[m.name] = call } else { c.methods[m.name] = call }
            if m.isPrivate { c.privateNames.insert(m.name) }
        }
        registerClass(c)
    }

    func execBlock(_ stmts: [Stmt], _ env: Env) throws -> Flow {
        let inner = Env(parent: env)
        try hoistFuncs(stmts, inner)
        for s in stmts { let f = try exec(s, inner); if case .normal = f { continue }; return f }
        return .normal
    }
    func hoistFuncs(_ stmts: [Stmt], _ env: Env) throws {
        for s in stmts { if case .funcDecl(let f) = s.kind {
            env.define(f.name, .function(Callable(.user(name: f.name, params: f.params, ret: f.ret, body: f.body, env: env, owner: nil))), mutable: false)
        } }
    }

    func exec(_ s: Stmt, _ env: Env) throws -> Flow {
        try tick(s.line, s.column)
        switch s.kind {
        case .expr(let e): _ = try eval(e, env)
        case .varDecl(let n, let t, let v, let m):
            let val = try v.map { try eval($0, env) } ?? .null
            env.define(n, try coerce(val, t, ctx: "variable '\(n)'", line: s.line), mutable: m, type: t)
        case .block(let b): return try execBlock(b, env)
        case .ifS(let c, let th, let el):
            if try eval(c, env).truthy { return try execBlock(th, env) }
            if let el = el { return try execBlock(el, env) }
        case .whileS(let c, let body):
            while try eval(c, env).truthy {
                switch try execBlock(body, env) { case .brk: return .normal; case .ret(let v): return .ret(v); default: break }
                try tick(s.line, s.column)
            }
        case .forIn(let n, let it, let body):
            if case .range(let a, let b) = it.kind {
                guard case .int(let lo) = try eval(a, env), case .int(let hi) = try eval(b, env) else { throw rtErr(it.line, it.column, "R050", "El rango requiere enteros") }
                var i = lo
                while i < hi {
                    let loopEnv = Env(parent: env); loopEnv.define(n, .int(i))
                    switch try execBlock(body, loopEnv) { case .brk: return .normal; case .ret(let v): return .ret(v); default: break }
                    i += 1
                }
                return .normal
            }
            let coll = try eval(it, env)
            var seq: [Value]
            switch coll {
            case .array(let a): seq = a.items
            case .dict(let d): seq = d.order.map(\.value)
            case .string(let str): seq = str.map { .string(String($0)) }
            default: throw rtErr(it.line, it.column, "R051", "No se puede iterar sobre \(coll.typeName)")
            }
            for v in seq {
                let loopEnv = Env(parent: env); loopEnv.define(n, v)
                switch try execBlock(body, loopEnv) { case .brk: return .normal; case .ret(let r): return .ret(r); default: break }
            }
        case .ret(let e): return .ret(try e.map { try eval($0, env) } ?? .null)
        case .brk: return .brk
        case .cont: return .cont
        case .funcDecl(let f):
            if env.vars[f.name] == nil {
                env.define(f.name, .function(Callable(.user(name: f.name, params: f.params, ret: f.ret, body: f.body, env: env, owner: nil))), mutable: false)
            }
        case .classDecl(let d):
            if env !== globals || classes[d.name] == nil { try declareClass(d, env) }
        case .importS(let path): try doImport(path, s)
        case .tryS(let body, let name, let cb, let fb):
            var result: Flow = .normal
            do {
                do { result = try execBlock(body, env) }
                catch let t as ThrownValue where cb != nil { result = try runCatch(name, cb!, t.value, env) }
                catch let e as CYNError where cb != nil && e.diagnostic.code != "R900" && e.diagnostic.code != "R901" {
                    result = try runCatch(name, cb!, .string(e.diagnostic.message), env)
                }
            } catch { if let fb = fb { _ = try execBlock(fb, env) }; throw error }
            if let fb = fb { let f = try execBlock(fb, env); if case .normal = f {} else { return f } }
            return result
        case .throwS(let e): throw ThrownValue(value: try eval(e, env), line: s.line)
        case .emit(let n, let args):
            try emit(n, try args.map { try eval($0, env) })
        case .onS(let n, let ps, let body):
            handlers[n, default: []].append(Callable(.user(name: n, params: ps, ret: nil, body: body, env: env, owner: nil)))
        }
        return .normal
    }
    func runCatch(_ name: String?, _ body: [Stmt], _ v: Value, _ env: Env) throws -> Flow {
        let e = Env(parent: env); if let n = name { e.define(n, v) }
        return try execBlock(body, e)
    }
    func doImport(_ path: [String], _ s: Stmt) throws {
        let key = path.joined(separator: ".")
        if builtinModules.contains(key) || builtinModules.contains(where: { key.hasPrefix($0 + ".") }) { return }
        if loadedModules.contains(key) { return }
        guard let loader = moduleLoader, let prog = try loader(path) else {
            throw rtErr(s.line, s.column, "R060", "Módulo no encontrado: \(key)")
        }
        loadedModules.insert(key)
        let prev = file; file = prog.file; defer { file = prev }
        try hoist(prog.statements, env: globals)
        for st in prog.statements { _ = try exec(st, globals) }
    }

    // MARK: calls
    public func call(_ f: Value, _ args: [Value]) throws -> Value {
        switch f {
        case .function(let c): return try callCallable(c, args: args, boundSelf: c.boundSelf, line: 0)
        case .cls(let c): return .object(try instantiate(c, args: args))
        default: throw rtErr(0, 0, "R070", "\(f.typeName) no es invocable")
        }
    }
    public func callMethod(_ inst: Instance, _ name: String, _ args: [Value]) throws -> Value? {
        if let m = inst.cls.findMethod(name) { return try callCallable(m, args: args, boundSelf: inst, line: 0) }
        if let n = inst.cls.findNative(name) { return try n(self, inst, args) }
        return nil
    }
    func callCallable(_ c: Callable, args: [Value], boundSelf: Instance?, line: Int) throws -> Value {
        switch c.impl {
        case .native(_, let fn): return try fn(self, args)
        case .user(let name, let params, let ret, let body, let cenv, let owner):
            depth += 1; defer { depth -= 1 }
            if depth > limits.maxCallDepth { throw rtErr(line, 0, "R902", "Desbordamiento de pila: más de \(limits.maxCallDepth) llamadas anidadas") }
            let required = params.filter { $0.defaultValue == nil }.count
            if args.count < required || args.count > params.count {
                let exp = required == params.count ? "\(required)" : "\(required)-\(params.count)"
                throw rtErr(line, 0, "R071", "'\(name)' espera \(exp) argumento(s) y recibió \(args.count)")
            }
            let env = Env(parent: cenv); env.selfObj = boundSelf; env.owner = owner
            for (i, p) in params.enumerated() {
                let v = i < args.count ? args[i] : try eval(p.defaultValue!, env)
                env.define(p.name, try coerce(v, p.type, ctx: "parámetro '\(p.name)' de \(name)", line: line), type: p.type)
            }
            try hoistFuncs(body, env)
            var result: Value = .null
            for s in body {
                let f = try exec(s, env)
                if case .ret(let v) = f { result = v; break }
            }
            if let r = ret, r.name != "Void" { return try coerce(result, r, ctx: "retorno de \(name)", line: line) }
            return result
        }
    }

    // MARK: expressions
    func eval(_ e: Expr, _ env: Env) throws -> Value {
        try tick(e.line, e.column)
        switch e.kind {
        case .int(let v): return .int(v)
        case .float(let v): return .float(v)
        case .string(let s): return .string(s)
        case .bool(let b): return .bool(b)
        case .null: return .null
        case .interp: return .null
        case .ident(let n): return try lookup(n, env, e.line, e.column)
        case .selfRef:
            var k: Env? = env
            while let x = k { if let s = x.selfObj { return .object(s) }; k = x.parent }
            throw rtErr(e.line, e.column, "R003", "'self' solo es válido dentro de un método")
        case .superRef: throw rtErr(e.line, e.column, "R003", "'super' debe usarse como super.metodo(...)")
        case .array(let items):
            return .array(ArrayBox(try items.map { try eval($0, env) }))
        case .dict(let pairs):
            let d = DictBox()
            for (k, v) in pairs { d.set(try dkey(try eval(k, env), e), try eval(v, env)) }
            return .dict(d)
        case .unary(let op, let x):
            let v = try eval(x, env)
            if op == "-" {
                switch v { case .int(let i): if i == Int.min { throw rtErr(e.line, e.column, "R084", "Desbordamiento de entero") }; return .int(-i); case .float(let f): return .float(-f)
                default: throw rtErr(e.line, e.column, "R080", "No se puede negar \(v.typeName)") }
            }
            return .bool(!v.truthy)
        case .logical(let op, let a, let b):
            let l = try eval(a, env)
            if op == "&&" { return l.truthy ? try eval(b, env) : l }
            if op == "||" { return l.truthy ? l : try eval(b, env) }
            if case .null = l { return try eval(b, env) }; return l
        case .binary(let op, let a, let b): return try binary(op, try eval(a, env), try eval(b, env), e)
        case .range(let a, let b):
            guard case .int(let lo) = try eval(a, env), case .int(let hi) = try eval(b, env) else { throw rtErr(e.line, e.column, "R050", "El rango requiere enteros") }
            if hi - lo > limits.maxArray { throw rtErr(e.line, e.column, "R903", "Rango demasiado grande") }
            return .array(ArrayBox(lo < hi ? (lo..<hi).map { .int($0) } : []))
        case .assign(let target, let op, let rhs): return try assign(target, op, rhs, env, e)
        case .member(let t, let name): return try member(t, name, env, e)
        case .index(let t, let i): return try index(try eval(t, env), try eval(i, env), e)
        case .call(let callee, let argEs): return try evalCall(callee, argEs, env, e)
        case .new(let name, let argEs):
            guard let c = classes[name] ?? { if case .cls(let k)? = globals.vars[name]?.value { return k }; return nil }() else {
                throw rtErr(e.line, e.column, "R042", "Clase desconocida: \(name)")
            }
            return .object(try instantiate(c, args: try argEs.map { try eval($0, env) }, line: e.line))
        case .lambda(let ps, let body):
            return .function(Callable(.user(name: "<lambda>", params: ps, ret: nil, body: body, env: env, owner: nil)))
        }
    }

    func dkey(_ v: Value, _ e: Expr) throws -> DKey {
        switch v {
        case .int(let i): return .int(i); case .string(let s): return .string(s); case .bool(let b): return .bool(b)
        case .float(let f) where f == f.rounded(): return .int(Int(f))
        default: throw rtErr(e.line, e.column, "R081", "Clave de diccionario inválida: \(v.typeName)")
        }
    }

    func evalCall(_ callee: Expr, _ argEs: [Expr], _ env: Env, _ e: Expr) throws -> Value {
        // super.method(...)
        if case .member(let t, let name) = callee.kind, case .superRef = t.kind {
            var k: Env? = env; var inst: Instance?; var owner: ClassDef?
            while let x = k { if let s = x.selfObj { inst = s; owner = x.owner; break }; k = x.parent }
            guard let s = inst, let o = owner, let sup = o.superclass else { throw rtErr(e.line, e.column, "R003", "'super' no disponible aquí") }
            let args = try argEs.map { try eval($0, env) }
            if let m = sup.findMethod(name) { return try callCallable(m, args: args, boundSelf: s, line: e.line) }
            if let n = sup.findNative(name) { return try n(self, s, args) }
            if name == "init" { return .null }
            throw rtErr(e.line, e.column, "R004", "La clase base \(sup.name) no tiene el método '\(name)'")
        }
        let f = try eval(callee, env)
        let args = try argEs.map { try eval($0, env) }
        switch f {
        case .function(let c): return try callCallable(c, args: args, boundSelf: c.boundSelf, line: e.line)
        case .cls(let c): return .object(try instantiate(c, args: args, line: e.line))
        default: throw rtErr(e.line, e.column, "R070", "\(f.typeName) no es invocable")
        }
    }

    func member(_ t: Expr, _ name: String, _ env: Env, _ e: Expr) throws -> Value {
        let target = try eval(t, env)
        var viaSelf = false; if case .selfRef = t.kind { viaSelf = true }
        return try getMember(target, name, viaSelf: viaSelf, e)
    }

    public func getMember(_ target: Value, _ name: String, viaSelf: Bool = false, _ e: Expr? = nil) throws -> Value {
        let (l, c) = (e?.line ?? 0, e?.column ?? 0)
        switch target {
        case .object(let o):
            if !viaSelf && o.cls.isPrivate(name) { throw rtErr(l, c, "R005", "'\(name)' es privado en \(o.cls.name)") }
            if let v = try selfMember(o, name, owner: nil) { return v }
            throw rtErr(l, c, "R004", "\(o.cls.name) no tiene el miembro '\(name)'")
        case .cls(let k):
            var cc: ClassDef? = k
            while let x = cc { if let s = x.statics[name] { return .function(s) }; cc = x.superclass }
            if name == "name" { return .string(k.name) }
            throw rtErr(l, c, "R004", "La clase \(k.name) no tiene el miembro estático '\(name)'")
        case .native(let n):
            if let v = try n.getMember(name, interp: self) { return v }
            throw rtErr(l, c, "R004", "\(n.typeName) no tiene el miembro '\(name)'")
        case .null: throw rtErr(l, c, "R006", "Acceso a '\(name)' sobre null")
        default:
            if let v = try builtinMember(target, name, l, c) { return v }
            throw rtErr(l, c, "R004", "\(target.typeName) no tiene el miembro '\(name)'")
        }
    }

    func index(_ t: Value, _ i: Value, _ e: Expr) throws -> Value {
        switch (t, i) {
        case (.array(let a), .int(let n)):
            guard n >= 0 && n < a.items.count else { throw rtErr(e.line, e.column, "R082", "Índice \(n) fuera de rango (tamaño \(a.items.count))") }
            return a.items[n]
        case (.dict(let d), _): return d.map[try dkey(i, e)] ?? .null
        case (.string(let s), .int(let n)):
            let chars = Array(s)
            guard n >= 0 && n < chars.count else { throw rtErr(e.line, e.column, "R082", "Índice \(n) fuera de rango") }
            return .string(String(chars[n]))
        default: throw rtErr(e.line, e.column, "R083", "No se puede indexar \(t.typeName) con \(i.typeName)")
        }
    }

    func assign(_ target: Expr, _ op: String, _ rhs: Expr, _ env: Env, _ e: Expr) throws -> Value {
        func combine(_ old: Value) throws -> Value {
            let r = try eval(rhs, env)
            if op == "=" { return r }
            return try binary(String(op.dropLast()), old, r, e)
        }
        switch target.kind {
        case .ident(let n):
            let old = op == "=" ? Value.null : try lookup(n, env, e.line, e.column)
            let v = try combine(old); try assignVar(n, v, env, e.line, e.column); return v
        case .member(let t, let name):
            let obj = try eval(t, env)
            var viaSelf = false; if case .selfRef = t.kind { viaSelf = true }
            switch obj {
            case .object(let o):
                if !viaSelf && o.cls.isPrivate(name) { throw rtErr(e.line, e.column, "R005", "'\(name)' es privado en \(o.cls.name)") }
                let old = op == "=" ? Value.null : try getMember(obj, name, viaSelf: viaSelf, e)
                let v = try combine(old); try setField(o, name, v, e.line, e.column); return v
            case .native(let n):
                let old = op == "=" ? Value.null : try getMember(obj, name, e)
                let v = try combine(old)
                if try !n.setMember(name, v, interp: self) { throw rtErr(e.line, e.column, "R007", "\(n.typeName).\(name) es de solo lectura o no existe") }
                return v
            default: throw rtErr(e.line, e.column, "R007", "No se puede asignar a un miembro de \(obj.typeName)")
            }
        case .index(let t, let i):
            let coll = try eval(t, env), idx = try eval(i, env)
            switch coll {
            case .array(let a):
                guard case .int(let n) = idx, n >= 0 && n < a.items.count else { throw rtErr(e.line, e.column, "R082", "Índice fuera de rango") }
                let v = try combine(a.items[n]); a.items[n] = v; return v
            case .dict(let d):
                let k = try dkey(idx, e); let v = try combine(d.map[k] ?? .null); d.set(k, v); return v
            default: throw rtErr(e.line, e.column, "R083", "No se puede asignar por índice en \(coll.typeName)")
            }
        default: throw rtErr(e.line, e.column, "R005", "Destino de asignación inválido")
        }
    }

    func checkString(_ s: String, _ e: Expr) throws {
        if s.utf8.count > limits.maxString { throw rtErr(e.line, e.column, "R904", "Cadena demasiado grande (límite \(limits.maxString) bytes)") }
    }
    func binary(_ op: String, _ a: Value, _ b: Value, _ e: Expr) throws -> Value {
        switch op {
        case "==": return .bool(valuesEqual(a, b))
        case "!=": return .bool(!valuesEqual(a, b))
        default: break
        }
        func bad() -> CYNError { rtErr(e.line, e.column, "R080", "Operador '\(op)' no aplicable a \(a.typeName) y \(b.typeName)") }
        switch (a, b) {
        case (.int(let x), .int(let y)):
            switch op {
            case "+": let (r, o) = x.addingReportingOverflow(y); if o { throw rtErr(e.line, e.column, "R084", "Desbordamiento de entero") }; return .int(r)
            case "-": let (r, o) = x.subtractingReportingOverflow(y); if o { throw rtErr(e.line, e.column, "R084", "Desbordamiento de entero") }; return .int(r)
            case "*": let (r, o) = x.multipliedReportingOverflow(by: y); if o { throw rtErr(e.line, e.column, "R084", "Desbordamiento de entero") }; return .int(r)
            case "/": if y == 0 { throw rtErr(e.line, e.column, "R085", "División por cero") }; let (q, o) = x.dividedReportingOverflow(by: y); if o { throw rtErr(e.line, e.column, "R084", "Desbordamiento de entero") }; return .int(q)
            case "%": if y == 0 { throw rtErr(e.line, e.column, "R085", "División por cero") }; return .int(y == -1 ? 0 : x % y)
            case "<": return .bool(x < y); case ">": return .bool(x > y)
            case "<=": return .bool(x <= y); case ">=": return .bool(x >= y)
            default: throw bad()
            }
        case (.string(let x), _) where op == "+": let r = x + b.display(); try checkString(r, e); return .string(r)
        case (_, .string(let y)) where op == "+": let r = a.display() + y; try checkString(r, e); return .string(r)
        case (.string(let x), .string(let y)):
            switch op { case "<": return .bool(x < y); case ">": return .bool(x > y); case "<=": return .bool(x <= y); case ">=": return .bool(x >= y); default: throw bad() }
        case (.array(let x), .array(let y)) where op == "+":
            if x.items.count + y.items.count > limits.maxArray { throw rtErr(e.line, e.column, "R903", "Array demasiado grande") }
            return .array(ArrayBox(x.items + y.items))
        default:
            guard let x = a.asDouble, let y = b.asDouble else { throw bad() }
            switch op {
            case "+": return .float(x + y); case "-": return .float(x - y); case "*": return .float(x * y)
            case "/": if y == 0 { throw rtErr(e.line, e.column, "R085", "División por cero") }; return .float(x / y)
            case "%": if y == 0 { throw rtErr(e.line, e.column, "R085", "División por cero") }; return .float(fmod(x, y))
            case "<": return .bool(x < y); case ">": return .bool(x > y)
            case "<=": return .bool(x <= y); case ">=": return .bool(x >= y)
            default: throw bad()
            }
        }
    }
}

struct SplitMix { var s: UInt64
    init(seed: UInt64) { s = seed }
    mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
    mutating func double() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
