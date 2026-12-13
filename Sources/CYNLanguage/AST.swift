import Foundation

public struct TypeRef: Equatable, Sendable {
    public var name: String
    public var optional: Bool
    public var args: [TypeRef] = []
    public var text: String { name + (args.isEmpty ? "" : "<" + args.map(\.text).joined(separator: ",") + ">") + (optional ? "?" : "") }
}

public struct Param: Sendable { public var name: String; public var type: TypeRef?; public var defaultValue: Expr?; public var line: Int }

public final class Expr: @unchecked Sendable {
    public indirect enum Kind {
        case int(Int), float(Double), string(String), bool(Bool), null
        case interp([Expr])                       // string concatenation pieces (reserved)
        case ident(String)
        case selfRef, superRef
        case array([Expr]), dict([(Expr, Expr)])
        case unary(String, Expr)
        case binary(String, Expr, Expr)
        case logical(String, Expr, Expr)
        case assign(Expr, String, Expr)           // target, op ("=", "+=" ...), value
        case call(Expr, [Expr])
        case member(Expr, String)
        case index(Expr, Expr)
        case new(String, [Expr])
        case lambda([Param], [Stmt])
        case range(Expr, Expr)
    }
    public let kind: Kind; public let line: Int; public let column: Int
    init(_ k: Kind, _ l: Int, _ c: Int) { kind = k; line = l; column = c }
}

public final class Stmt: @unchecked Sendable {
    public indirect enum Kind {
        case expr(Expr)
        case varDecl(name: String, type: TypeRef?, value: Expr?, mutable: Bool)
        case block([Stmt])
        case ifS(Expr, [Stmt], [Stmt]?)
        case whileS(Expr, [Stmt])
        case forIn(String, Expr, [Stmt])
        case ret(Expr?)
        case brk, cont
        case funcDecl(FuncDecl)
        case classDecl(ClassDecl)
        case importS([String])
        case tryS([Stmt], String?, [Stmt]?, [Stmt]?)   // cuerpo, variable del catch, cuerpo del catch (nil = sin cláusula catch), finally
        case throwS(Expr)
        case emit(String, [Expr])
        case onS(String, [Param], [Stmt])
    }
    public let kind: Kind; public let line: Int; public let column: Int
    init(_ k: Kind, _ l: Int, _ c: Int) { kind = k; line = l; column = c }
}

public final class FuncDecl: @unchecked Sendable {
    public let name: String; public let params: [Param]; public let ret: TypeRef?; public let body: [Stmt]
    public let isStatic: Bool; public let isPrivate: Bool; public let line: Int
    init(name: String, params: [Param], ret: TypeRef?, body: [Stmt], isStatic: Bool, isPrivate: Bool, line: Int) {
        self.name = name; self.params = params; self.ret = ret; self.body = body
        self.isStatic = isStatic; self.isPrivate = isPrivate; self.line = line
    }
}

public struct FieldDecl: Sendable { public var name: String; public var type: TypeRef?; public var value: Expr?; public var mutable: Bool; public var isPrivate: Bool; public var line: Int }

public final class ClassDecl: @unchecked Sendable {
    public let name: String; public let superName: String?
    public let fields: [FieldDecl]; public let methods: [FuncDecl]; public let line: Int
    init(name: String, superName: String?, fields: [FieldDecl], methods: [FuncDecl], line: Int) {
        self.name = name; self.superName = superName; self.fields = fields; self.methods = methods; self.line = line
    }
}

public struct Program: Sendable { public var statements: [Stmt]; public var file: String }
