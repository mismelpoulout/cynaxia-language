package com.cynaxia.cyn

internal class TypeRef(val name: String, val optional: Boolean, val args: List<TypeRef>) {
    val text: String
        get() = name + (if (args.isEmpty()) "" else args.joinToString(",", "<", ">") { it.text }) + if (optional) "?" else ""
}

internal class Param(val name: String, val type: TypeRef?, val default: Expr?, val line: Int)

internal class FuncDecl(
    val name: String, val params: List<Param>, val ret: TypeRef?, val body: List<Stmt>,
    val isStatic: Boolean, val isPrivate: Boolean, val line: Int,
)

internal class FieldDecl(
    val name: String, val type: TypeRef?, val value: Expr?, val mutable: Boolean, val isPrivate: Boolean, val line: Int,
)

internal class ClassDecl(
    val name: String, val superName: String?, val fields: List<FieldDecl>, val methods: List<FuncDecl>, val line: Int,
)

internal sealed class Expr(val line: Int, val column: Int) {
    class Lit(val value: Any?, l: Int, c: Int) : Expr(l, c)
    class Ident(val name: String, l: Int, c: Int) : Expr(l, c)
    class Self(l: Int, c: Int) : Expr(l, c)
    class Super(l: Int, c: Int) : Expr(l, c)
    class Arr(val items: List<Expr>, l: Int, c: Int) : Expr(l, c)
    class Dict(val pairs: List<Pair<Expr, Expr>>, l: Int, c: Int) : Expr(l, c)
    class Unary(val op: String, val operand: Expr, l: Int, c: Int) : Expr(l, c)
    class Binary(val op: String, val left: Expr, val right: Expr, l: Int, c: Int) : Expr(l, c)
    class Logical(val op: String, val left: Expr, val right: Expr, l: Int, c: Int) : Expr(l, c)
    class Assign(val target: Expr, val op: String, val value: Expr, l: Int, c: Int) : Expr(l, c)
    class Call(val callee: Expr, val args: List<Expr>, l: Int, c: Int) : Expr(l, c)
    class Member(val target: Expr, val name: String, l: Int, c: Int) : Expr(l, c)
    class Index(val target: Expr, val index: Expr, l: Int, c: Int) : Expr(l, c)
    class New(val name: String, val args: List<Expr>, l: Int, c: Int) : Expr(l, c)
    class Lambda(val params: List<Param>, val body: List<Stmt>, l: Int, c: Int) : Expr(l, c)
    class Range(val from: Expr, val to: Expr, l: Int, c: Int) : Expr(l, c)
}

internal sealed class Stmt(val line: Int, val column: Int) {
    class Expression(val expr: Expr, l: Int, c: Int) : Stmt(l, c)
    class Var(val name: String, val type: TypeRef?, val value: Expr?, val mutable: Boolean, l: Int, c: Int) : Stmt(l, c)
    class Block(val body: List<Stmt>, l: Int, c: Int) : Stmt(l, c)
    class If(val cond: Expr, val then: List<Stmt>, val otherwise: List<Stmt>?, l: Int, c: Int) : Stmt(l, c)
    class While(val cond: Expr, val body: List<Stmt>, l: Int, c: Int) : Stmt(l, c)
    class For(val name: String, val iterable: Expr, val body: List<Stmt>, l: Int, c: Int) : Stmt(l, c)
    class Return(val value: Expr?, l: Int, c: Int) : Stmt(l, c)
    class Break(l: Int, c: Int) : Stmt(l, c)
    class Continue(l: Int, c: Int) : Stmt(l, c)
    class Function(val decl: FuncDecl, l: Int, c: Int) : Stmt(l, c)
    class Class(val decl: ClassDecl, l: Int, c: Int) : Stmt(l, c)
    class Import(val path: List<String>, l: Int, c: Int) : Stmt(l, c)
    class Try(
        val body: List<Stmt>, val name: String?, val catchBody: List<Stmt>?, val finallyBody: List<Stmt>?, l: Int, c: Int,
    ) : Stmt(l, c)
    class Throw(val value: Expr, l: Int, c: Int) : Stmt(l, c)
    class Emit(val name: String, val args: List<Expr>, l: Int, c: Int) : Stmt(l, c)
    class On(val name: String, val params: List<Param>, val body: List<Stmt>, l: Int, c: Int) : Stmt(l, c)
}

/** Programa ya analizado. Es inmutable y puede ejecutarse varias veces. */
class Program internal constructor(internal val statements: List<Stmt>, val file: String)
