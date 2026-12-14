import Foundation

final class MathModule: NativeObject {
    var typeName: String { "Math" }
    func getMember(_ name: String, interp: Interpreter) throws -> Value? {
        func f1(_ fn: @escaping (Double) -> Double) -> Value {
            .function(Callable(.native(name: name, fn: { _, a in
                guard a.count == 1, let x = a[0].asDouble else { throw interp.rtErr(0, 0, "R100", "Math.\(name) espera 1 número") }
                return .float(fn(x)) })))
        }
        func f2(_ fn: @escaping (Double, Double) -> Double) -> Value {
            .function(Callable(.native(name: name, fn: { _, a in
                guard a.count == 2, let x = a[0].asDouble, let y = a[1].asDouble else { throw interp.rtErr(0, 0, "R100", "Math.\(name) espera 2 números") }
                return .float(fn(x, y)) })))
        }
        switch name {
        case "pi": return .float(Double.pi)
        case "sin": return f1(sin); case "cos": return f1(cos); case "tan": return f1(tan)
        case "atan2": return f2(atan2); case "pow": return f2(pow); case "sqrt": return f1(sqrt)
        case "lerp":
            return .function(Callable(.native(name: name, fn: { _, a in
                guard a.count == 3, let x = a[0].asDouble, let y = a[1].asDouble, let t = a[2].asDouble else { throw interp.rtErr(0, 0, "R100", "Math.lerp espera 3 números") }
                return .float(x + (y - x) * t) })))
        case "random": return .function(Callable(.native(name: name, fn: { i, _ in .float(i.rng.double()) })))
        case "randomInt":
            return .function(Callable(.native(name: name, fn: { i, a in
                guard a.count == 2, case .int(let lo) = a[0], case .int(let hi) = a[1], lo <= hi else { throw interp.rtErr(0, 0, "R100", "Math.randomInt(lo, hi) espera dos enteros con lo <= hi") }
                return .int(lo + Int(i.rng.next() % UInt64(hi - lo + 1))) })))
        case "seed": return .function(Callable(.native(name: name, fn: { i, a in
            if case .int(let s)? = a.first { i.randomSeed(UInt64(bitPattern: Int64(s))) }; return .null })))
        default: return nil
        }
    }
}

extension Interpreter {
    func argErr(_ fn: String, _ msg: String) -> CYNError { rtErr(0, 0, "R100", "\(fn): \(msg)") }

    func installStdlib() {
        defineNative("print") { i, a in i.output(a.map { $0.display() }.joined(separator: " ")); return .null }
        defineNative("str") { i, a in guard a.count == 1 else { throw i.argErr("str", "espera 1 argumento") }; return .string(a[0].display()) }
        defineNative("int") { i, a in
            guard a.count == 1 else { throw i.argErr("int", "espera 1 argumento") }
            switch a[0] {
            case .int: return a[0]
            case .float(let f): guard f.isFinite, abs(f) < 9e18 else { throw i.argErr("int", "valor fuera de rango") }; return .int(Int(f))
            case .string(let s): if let v = Int(s.trimmingCharacters(in: .whitespaces)) { return .int(v) }; throw i.argErr("int", "no se puede convertir \"\(s)\"")
            case .bool(let b): return .int(b ? 1 : 0)
            default: throw i.argErr("int", "no se puede convertir \(a[0].typeName)")
            }
        }
        defineNative("float") { i, a in
            guard a.count == 1 else { throw i.argErr("float", "espera 1 argumento") }
            if let d = a[0].asDouble { return .float(d) }
            if case .string(let s) = a[0], let d = Double(s.trimmingCharacters(in: .whitespaces)) { return .float(d) }
            throw i.argErr("float", "no se puede convertir \(a[0].typeName)")
        }
        defineNative("type") { i, a in guard a.count == 1 else { throw i.argErr("type", "espera 1 argumento") }; return .string(a[0].typeName) }
        defineNative("len") { i, a in
            guard a.count == 1 else { throw i.argErr("len", "espera 1 argumento") }
            switch a[0] { case .array(let x): return .int(x.items.count); case .string(let s): return .int(s.count); case .dict(let d): return .int(d.order.count)
            default: throw i.argErr("len", "\(a[0].typeName) no tiene longitud") }
        }
        func num1(_ n: String, _ f: @escaping (Double) -> Double, keepInt: Bool = true) {
            defineNative(n) { i, a in
                guard a.count == 1, let x = a[0].asDouble else { throw i.argErr(n, "espera 1 número") }
                if case .int(let v) = a[0], keepInt {
                    if n == "abs" && v == Int.min { throw i.rtErr(0, 0, "R084", "Desbordamiento de entero") }
                    return .int(n == "abs" ? abs(v) : v)
                }
                let r = f(x)
                if n == "abs" { return .float(r) }
                guard r.isFinite, abs(r) < 9.2e18 else { throw i.argErr(n, "valor fuera de rango") }
                return .int(Int(r))
            }
        }
        num1("abs", { abs($0) }); num1("floor", { floor($0) }); num1("ceil", { ceil($0) }); num1("round", { $0.rounded() })
        defineNative("sqrt") { i, a in guard a.count == 1, let x = a[0].asDouble, x >= 0 else { throw i.argErr("sqrt", "espera un número >= 0") }; return .float(sqrt(x)) }
        func ext(_ n: String, _ pick: @escaping (Double, Double) -> Bool) {
            defineNative(n) { i, a in
                guard a.count >= 2 else { throw i.argErr(n, "espera al menos 2 números") }
                var best = a[0]
                guard best.asDouble != nil else { throw i.argErr(n, "argumentos no numéricos") }
                for v in a.dropFirst() {
                    guard let d = v.asDouble else { throw i.argErr(n, "argumentos no numéricos") }
                    if pick(d, best.asDouble!) { best = v }
                }
                return best
            }
        }
        ext("max") { $0 > $1 }; ext("min") { $0 < $1 }
        defineNative("clamp") { i, a in
            guard a.count == 3, let v = a[0].asDouble, let lo = a[1].asDouble, let hi = a[2].asDouble else { throw i.argErr("clamp", "espera 3 números") }
            let r = Swift.min(Swift.max(v, lo), hi)
            if case .int = a[0], case .int = a[1], case .int = a[2] { return .int(Int(r)) }
            return .float(r)
        }
        defineNative("instanceOf") { i, a in
            guard a.count == 2, case .cls(let c) = a[1] else { throw i.argErr("instanceOf", "espera (objeto, Clase)") }
            if case .object(let o) = a[0] { return .bool(o.cls.isSubclass(of: c)) }; return .bool(false)
        }
        defineNative("assert") { i, a in
            guard !a.isEmpty else { throw i.argErr("assert", "espera una condición") }
            if !a[0].truthy { throw ThrownValue(value: .string(a.count > 1 ? a[1].display() : "Aserción fallida"), line: 0) }
            return .null
        }
        defineGlobal("Math", .native(MathModule()))
        globals.define("Events", .native(EventsModule(self)), mutable: false)
    }

    func builtinMember(_ t: Value, _ name: String, _ l: Int, _ c: Int) throws -> Value? {
        func fn(_ body: @escaping (Interpreter, [Value]) throws -> Value) -> Value { .function(Callable(.native(name: name, fn: body))) }
        func need(_ a: [Value], _ n: Int) throws { if a.count != n { throw rtErr(l, c, "R100", "\(name) espera \(n) argumento(s)") } }
        switch t {
        case .array(let arr):
            switch name {
            case "length", "count": return .int(arr.items.count)
            case "isEmpty": return .bool(arr.items.isEmpty)
            case "first": return arr.items.first ?? .null
            case "last": return arr.items.last ?? .null
            case "push": return fn { i, a in try need(a, 1); if arr.items.count >= i.limits.maxArray { throw i.rtErr(l, c, "R903", "Array demasiado grande") }; arr.items.append(a[0]); return .null }
            case "pop": return fn { _, _ in arr.items.popLast() ?? .null }
            case "contains": return fn { _, a in try need(a, 1); return .bool(arr.items.contains { valuesEqual($0, a[0]) }) }
            case "indexOf": return fn { _, a in try need(a, 1); return .int(arr.items.firstIndex { valuesEqual($0, a[0]) } ?? -1) }
            case "removeAt": return fn { i, a in
                try need(a, 1); guard case .int(let n) = a[0], n >= 0, n < arr.items.count else { throw i.rtErr(l, c, "R082", "Índice fuera de rango") }
                return arr.items.remove(at: n) }
            case "insert": return fn { i, a in
                try need(a, 2); guard case .int(let n) = a[0], n >= 0, n <= arr.items.count else { throw i.rtErr(l, c, "R082", "Índice fuera de rango") }
                arr.items.insert(a[1], at: n); return .null }
            case "clear": return fn { _, _ in arr.items.removeAll(); return .null }
            case "join": return fn { i, a in let r = arr.items.map { $0.display() }.joined(separator: a.first?.display() ?? ""); if r.utf8.count > i.limits.maxString { throw i.rtErr(l, c, "R904", "Cadena demasiado grande") }; return .string(r) }
            case "map": return fn { i, a in try need(a, 1); return .array(ArrayBox(try arr.items.map { try i.call(a[0], [$0]) })) }
            case "filter": return fn { i, a in try need(a, 1); return .array(ArrayBox(try arr.items.filter { try i.call(a[0], [$0]).truthy })) }
            case "each": return fn { i, a in try need(a, 1); for v in arr.items { _ = try i.call(a[0], [v]) }; return .null }
            case "reverse": return fn { _, _ in .array(ArrayBox(arr.items.reversed())) }
            case "sort": return fn { i, a in
                var err: Error?
                let sorted = arr.items.sorted { x, y in
                    if err != nil { return false }
                    do {
                        if let f = a.first { return try i.call(f, [x, y]).truthy }
                        guard let dx = x.asDouble, let dy = y.asDouble else {
                            if case .string(let s1) = x, case .string(let s2) = y { return s1 < s2 }
                            throw i.rtErr(l, c, "R100", "sort requiere valores comparables")
                        }
                        return dx < dy
                    } catch { err = error; return false }
                }
                if let e = err { throw e }
                return .array(ArrayBox(sorted)) }
            default: return nil
            }
        case .string(let s):
            switch name {
            case "length", "count": return .int(s.count)
            case "upper": return fn { _, _ in .string(s.uppercased()) }
            case "lower": return fn { _, _ in .string(s.lowercased()) }
            case "trim": return fn { _, _ in .string(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
            case "contains": return fn { _, a in try need(a, 1); return .bool(s.contains(a[0].display())) }
            case "startsWith": return fn { _, a in try need(a, 1); return .bool(s.hasPrefix(a[0].display())) }
            case "endsWith": return fn { _, a in try need(a, 1); return .bool(s.hasSuffix(a[0].display())) }
            case "replace": return fn { i, a in try need(a, 2); let r = s.replacingOccurrences(of: a[0].display(), with: a[1].display()); if r.utf8.count > i.limits.maxString { throw i.rtErr(l, c, "R904", "Cadena demasiado grande") }; return .string(r) }
            case "split": return fn { _, a in try need(a, 1)
                let sep = a[0].display(); if sep.isEmpty { return .array(ArrayBox(s.map { .string(String($0)) })) }
                return .array(ArrayBox(s.components(separatedBy: sep).map { .string($0) })) }
            case "substring": return fn { i, a in
                try need(a, 2); guard case .int(let lo) = a[0], case .int(let hi) = a[1], lo >= 0, hi >= lo, hi <= s.count else { throw i.rtErr(l, c, "R082", "Rango de substring inválido") }
                let ch = Array(s); return .string(String(ch[lo..<hi])) }
            default: return nil
            }
        case .dict(let d):
            switch name {
            case "count", "length": return .int(d.order.count)
            case "keys": return fn { _, _ in .array(ArrayBox(d.order.map(\.value))) }
            case "values": return fn { _, _ in .array(ArrayBox(d.order.map { d.map[$0]! })) }
            case "has": return fn { i, a in try need(a, 1); return .bool(d.map[try i.dkey(a[0], Expr(.null, l, c))] != nil) }
            case "remove": return fn { i, a in try need(a, 1); return d.remove(try i.dkey(a[0], Expr(.null, l, c))) ?? .null }
            default: return nil
            }
        case .function(let f):
            if name == "name" { return .string(f.name) }; return nil
        default: return nil
        }
    }
}

final class EventsModule: NativeObject {
    var typeName: String { "Events" }
    unowned let interp: Interpreter
    init(_ i: Interpreter) { interp = i }
    func getMember(_ name: String, interp: Interpreter) throws -> Value? {
        switch name {
        case "on":
            return .function(Callable(.native(name: "on", fn: { i, a in
                guard a.count == 2, case .string(let ev) = a[0], case .function(let f) = a[1] else { throw i.argErr("Events.on", "espera (nombre: String, manejador: Func)") }
                i.handlers[ev, default: []].append(f); return .null })))
        case "emit":
            return .function(Callable(.native(name: "emit", fn: { i, a in
                guard let f = a.first, case .string(let ev) = f else { throw i.argErr("Events.emit", "espera (nombre: String, ...args)") }
                try i.emit(ev, Array(a.dropFirst())); return .null })))
        case "clear":
            return .function(Callable(.native(name: "clear", fn: { i, _ in i.handlers.removeAll(); return .null })))
        default: return nil
        }
    }
}
