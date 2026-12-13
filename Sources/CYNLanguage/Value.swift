import Foundation

public final class ArrayBox { public var items: [Value]; public init(_ i: [Value] = []) { items = i } }

public enum DKey: Hashable { case int(Int), string(String), bool(Bool) }
public final class DictBox {
    public var order: [DKey] = []
    public var map: [DKey: Value] = [:]
    public init() {}
    public func set(_ k: DKey, _ v: Value) { if map[k] == nil { order.append(k) }; map[k] = v }
    public func remove(_ k: DKey) -> Value? {
        guard let v = map.removeValue(forKey: k) else { return nil }
        order.removeAll { $0 == k }; return v
    }
}
extension DKey {
    public var value: Value { switch self { case .int(let i): return .int(i); case .string(let s): return .string(s); case .bool(let b): return .bool(b) } }
}

/// Objects exposed by the host (engine) to scripts.
public protocol NativeObject: AnyObject {
    var typeName: String { get }
    func getMember(_ name: String, interp: Interpreter) throws -> Value?
    func setMember(_ name: String, _ value: Value, interp: Interpreter) throws -> Bool
}
extension NativeObject {
    public func setMember(_ name: String, _ value: Value, interp: Interpreter) throws -> Bool { false }
}

public final class Callable {
    public enum Impl {
        case user(name: String, params: [Param], ret: TypeRef?, body: [Stmt], env: Env, owner: ClassDef?)
        case native(name: String, fn: (Interpreter, [Value]) throws -> Value)
    }
    public let impl: Impl
    public var boundSelf: Instance?
    public init(_ i: Impl, boundSelf: Instance? = nil) { impl = i; self.boundSelf = boundSelf }
    public var name: String { switch impl { case .user(let n, _, _, _, _, _): return n; case .native(let n, _): return n } }
}

public typealias NativeMethod = (Interpreter, Instance, [Value]) throws -> Value

public final class ClassDef {
    public let name: String
    public let superclass: ClassDef?
    public var fields: [FieldDecl] = []
    public var methods: [String: Callable] = [:]
    public var statics: [String: Callable] = [:]
    public var privateNames: Set<String> = []
    public var nativeMethods: [String: NativeMethod] = [:]
    /// Called for each class in the chain (base first) when an instance is created.
    public var onCreate: ((Instance) -> Void)?
    public var getHook: ((Instance, String) -> Value?)?
    public var setHook: ((Instance, String, Value) -> Bool)?
    public init(name: String, superclass: ClassDef?) { self.name = name; self.superclass = superclass }
    public func isSubclass(of other: ClassDef) -> Bool {
        var c: ClassDef? = self
        while let k = c { if k === other { return true }; c = k.superclass }
        return false
    }
    public func findMethod(_ n: String) -> Callable? {
        var c: ClassDef? = self
        while let k = c { if let m = k.methods[n] { return m }; c = k.superclass }
        return nil
    }
    public func findNative(_ n: String) -> NativeMethod? {
        var c: ClassDef? = self
        while let k = c { if let m = k.nativeMethods[n] { return m }; c = k.superclass }
        return nil
    }
    public func chain() -> [ClassDef] { var r: [ClassDef] = []; var c: ClassDef? = self; while let k = c { r.insert(k, at: 0); c = k.superclass }; return r }
    public func isPrivate(_ n: String) -> Bool { chain().contains { $0.privateNames.contains(n) } }
}

public final class Instance {
    public let cls: ClassDef
    public var fields: [String: Value] = [:]
    public var fieldTypes: [String: TypeRef] = [:]
    public var immutable: Set<String> = []
    /// Host payload (e.g. the engine entity this script is attached to).
    public var host: AnyObject?
    public init(cls: ClassDef) { self.cls = cls }
}

public enum Value {
    case null, bool(Bool), int(Int), float(Double), string(String)
    case array(ArrayBox), dict(DictBox)
    case function(Callable), object(Instance), cls(ClassDef), native(NativeObject)

    public var typeName: String {
        switch self {
        case .null: return "Null"; case .bool: return "Bool"; case .int: return "Int"; case .float: return "Float"
        case .string: return "String"; case .array: return "Array"; case .dict: return "Dict"
        case .function: return "Function"; case .object(let o): return o.cls.name
        case .cls(let c): return "Class<\(c.name)>"; case .native(let n): return n.typeName
        }
    }
    public var truthy: Bool {
        switch self {
        case .null: return false
        case .bool(let b): return b
        case .int(let i): return i != 0
        case .float(let f): return f != 0
        case .string(let s): return !s.isEmpty
        default: return true
        }
    }
    public var asDouble: Double? { switch self { case .int(let i): return Double(i); case .float(let f): return f; default: return nil } }

    public func display(quoted: Bool = false) -> String {
        switch self {
        case .null: return "null"
        case .bool(let b): return b ? "true" : "false"
        case .int(let i): return String(i)
        case .float(let f):
            if f.isNaN { return "nan" }; if f.isInfinite { return f < 0 ? "-inf" : "inf" }
            if f == f.rounded() && abs(f) < 1e15 { return String(format: "%.1f", f) }
            return String(f)
        case .string(let s): return quoted ? "\"\(s)\"" : s
        case .array(let a): return "[" + a.items.map { $0.display(quoted: true) }.joined(separator: ", ") + "]"
        case .dict(let d): return "{" + d.order.map { "\($0.value.display(quoted: true)): \(d.map[$0]!.display(quoted: true))" }.joined(separator: ", ") + "}"
        case .function(let f): return "<func \(f.name)>"
        case .object(let o): return "<\(o.cls.name)>"
        case .cls(let c): return "<class \(c.name)>"
        case .native(let n): return "<\(n.typeName)>"
        }
    }
}

public func valuesEqual(_ a: Value, _ b: Value) -> Bool {
    switch (a, b) {
    case (.null, .null): return true
    case (.bool(let x), .bool(let y)): return x == y
    case (.int(let x), .int(let y)): return x == y
    case (.string(let x), .string(let y)): return x == y
    case (.int, .float), (.float, .int), (.float, .float): return a.asDouble! == b.asDouble!
    case (.array(let x), .array(let y)): return x === y || (x.items.count == y.items.count && zip(x.items, y.items).allSatisfy { valuesEqual($0, $1) })
    case (.dict(let x), .dict(let y)): return x === y
    case (.object(let x), .object(let y)): return x === y
    case (.native(let x), .native(let y)): return x === y
    case (.function(let x), .function(let y)): return x === y
    case (.cls(let x), .cls(let y)): return x === y
    default: return false
    }
}

public final class Env {
    struct Binding { var value: Value; var mutable: Bool; var type: TypeRef? }
    var vars: [String: Binding] = [:]
    let parent: Env?
    var selfObj: Instance?
    var owner: ClassDef?
    public init(parent: Env?) { self.parent = parent }
    public func define(_ n: String, _ v: Value, mutable: Bool = true, type: TypeRef? = nil) { vars[n] = Binding(value: v, mutable: mutable, type: type) }
}
