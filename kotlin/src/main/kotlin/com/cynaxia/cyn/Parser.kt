package com.cynaxia.cyn

private const val MAX_NESTING = 100
private val ASSIGN = setOf("=", "+=", "-=", "*=", "/=", "%=")

private class Level(val ops: Set<String>, val words: Set<String>, val kind: Char)

private val LEVELS = listOf(
    Level(setOf("??"), emptySet(), 'l'), Level(setOf("||"), setOf("or"), 'l'), Level(setOf("&&"), setOf("and"), 'l'),
    Level(setOf("==", "!="), emptySet(), 'b'), Level(setOf("<", ">", "<=", ">="), emptySet(), 'b'),
    Level(setOf(".."), emptySet(), 'r'), Level(setOf("+", "-"), emptySet(), 'b'), Level(setOf("*", "/", "%"), emptySet(), 'b'),
)

/** Lexer + parser (especificación §2 y §3). */
fun parse(source: String, file: String = "<input>"): Program {
    val parser = Parser(tokenize(source, file), file)
    try {
        return parser.program()
    } catch (e: StackOverflowError) {
        throw CynError("P001", "Programa demasiado anidado", file, parser.cur.line, parser.cur.column)
    }
}

private class Parser(private val toks: List<Token>, private val file: String) {
    private var p = 0
    private var nesting = 0
    val cur: Token get() = toks[p]

    private fun error(message: String, t: Token = cur, code: String = "P001") = CynError(code, message, file, t.line, t.column)
    private fun next(): Token = toks[p].also { if (p < toks.size - 1) p++ }
    private fun isOp(op: String) = cur.kind == T.OP && cur.value == op
    private fun isKw(word: String) = cur.kind == T.KEYWORD && cur.value == word
    private fun eatOp(op: String) = isOp(op).also { if (it) next() }
    private fun eatKw(word: String) = isKw(word).also { if (it) next() }
    private fun expectOp(op: String) {
        if (!eatOp(op)) throw error("Se esperaba '$op' pero se encontró ${if (cur.kind == T.EOF) "fin de archivo" else "'${cur.value}'"}")
    }
    private fun ident(): String =
        if (cur.kind == T.IDENT) next().value as String else throw error("Se esperaba un identificador")
    private fun memberName(): String =
        if (cur.kind == T.IDENT || cur.kind == T.KEYWORD) next().value as String else throw error("Se esperaba un nombre de miembro")
    private fun enter() {
        if (++nesting > MAX_NESTING) throw error("Programa demasiado anidado")
    }

    fun program(): Program {
        val out = ArrayList<Stmt>()
        while (cur.kind != T.EOF) { out.add(statement()); eatOp(";") }
        return Program(out, file)
    }

    private fun block(): List<Stmt> {
        expectOp("{")
        enter()
        val out = ArrayList<Stmt>()
        while (!isOp("}")) {
            if (cur.kind == T.EOF) throw error("Falta '}' para cerrar el bloque", code = "P002")
            out.add(statement()); eatOp(";")
        }
        expectOp("}")
        nesting--
        return out
    }

    private fun typeRef(): TypeRef {
        var name = ident()
        while (isOp(".") && toks[p + 1].kind == T.IDENT) { next(); name += "." + ident() }
        val args = ArrayList<TypeRef>()
        if (eatOp("<")) {
            enter()
            do args.add(typeRef()) while (eatOp(","))
            expectOp(">")
            nesting--
        }
        return TypeRef(name, eatOp("?"), args)
    }

    private fun params(): List<Param> {
        expectOp("(")
        val out = ArrayList<Param>()
        if (!isOp(")")) {
            do {
                val line = cur.line
                val name = ident()
                val type = if (eatOp(":")) typeRef() else null
                out.add(Param(name, type, if (eatOp("=")) expression() else null, line))
            } while (eatOp(","))
        }
        expectOp(")")
        return out
    }

    private fun funcDecl(isStatic: Boolean = false, isPrivate: Boolean = false): FuncDecl {
        val line = cur.line
        if (!eatKw("func")) throw error("Se esperaba 'func'")
        val name = ident()
        val params = params()
        val ret = if (eatOp("->")) typeRef() else null
        return FuncDecl(name, params, ret, block(), isStatic, isPrivate, line)
    }

    private fun statement(): Stmt {
        val t = cur
        val l = t.line
        val c = t.column
        if (t.kind == T.KEYWORD) {
            when (val k = t.value as String) {
                "import" -> {
                    next()
                    val path = arrayListOf(ident())
                    while (eatOp(".")) path.add(memberName())
                    return Stmt.Import(path, l, c)
                }
                "var", "let", "const" -> {
                    next()
                    val name = ident()
                    val type = if (eatOp(":")) typeRef() else null
                    val value = if (eatOp("=")) expression() else null
                    if (k != "var" && value == null) throw error("'$k' requiere un valor inicial", t, "P003")
                    return Stmt.Var(name, type, value, k == "var", l, c)
                }
                "func" -> if (toks[p + 1].kind == T.IDENT) return Stmt.Function(funcDecl(), l, c)
                "class" -> return Stmt.Class(classDecl(), l, c)
                "if" -> return ifStatement()
                "while" -> { next(); val cond = expression(); return Stmt.While(cond, block(), l, c) }
                "for" -> {
                    next()
                    val name = ident()
                    if (!eatKw("in")) throw error("Se esperaba 'in'")
                    val iterable = expression()
                    return Stmt.For(name, iterable, block(), l, c)
                }
                "return" -> {
                    next()
                    if (isOp("}") || isOp(";") || cur.newlineBefore || cur.kind == T.EOF) return Stmt.Return(null, l, c)
                    return Stmt.Return(expression(), l, c)
                }
                "break" -> { next(); return Stmt.Break(l, c) }
                "continue" -> { next(); return Stmt.Continue(l, c) }
                "throw" -> { next(); return Stmt.Throw(expression(), l, c) }
                "try" -> {
                    next()
                    val body = block()
                    var name: String? = null
                    var catchBody: List<Stmt>? = null
                    var finallyBody: List<Stmt>? = null
                    if (eatKw("catch")) {
                        if (eatOp("(")) { name = ident(); expectOp(")") }
                        else if (cur.kind == T.IDENT) name = next().value as String
                        catchBody = block()
                    }
                    if (eatKw("finally")) finallyBody = block()
                    if (catchBody == null && finallyBody == null) throw error("'try' requiere 'catch' o 'finally'", t, "P004")
                    return Stmt.Try(body, name, catchBody, finallyBody, l, c)
                }
                "emit" -> {
                    next()
                    val name = memberName()
                    return Stmt.Emit(name, if (eatOp("(")) arguments() else emptyList(), l, c)
                }
                "on" -> {
                    next()
                    val name = memberName()
                    val params = params()
                    return Stmt.On(name, params, block(), l, c)
                }
            }
        }
        if (isOp("{")) return Stmt.Block(block(), l, c)
        return Stmt.Expression(expression(), l, c)
    }

    private fun ifStatement(): Stmt {
        val t = next()
        val cond = expression()
        val then = block()
        var otherwise: List<Stmt>? = null
        if (eatKw("else")) {
            otherwise = if (isKw("if")) {
                enter()
                listOf(ifStatement()).also { nesting-- }
            } else block()
        }
        return Stmt.If(cond, then, otherwise, t.line, t.column)
    }

    private fun classDecl(): ClassDecl {
        val line = next().line
        val name = ident()
        val superName = if (eatKw("extends")) typeRef().name else null
        expectOp("{")
        val fields = ArrayList<FieldDecl>()
        val methods = ArrayList<FuncDecl>()
        while (!isOp("}")) {
            if (cur.kind == T.EOF) throw error("Falta '}' para cerrar la clase $name", code = "P002")
            var private = false
            var static = false
            while (true) {
                if (eatKw("private")) private = true else if (eatKw("static")) static = true else break
            }
            if (isKw("func")) methods.add(funcDecl(static, private))
            else if (isKw("var") || isKw("let") || isKw("const")) {
                val mutable = cur.value == "var"
                val fieldLine = next().line
                val fieldName = ident()
                val type = if (eatOp(":")) typeRef() else null
                val value = if (eatOp("=")) expression() else null
                fields.add(FieldDecl(fieldName, type, value, mutable, private, fieldLine))
            } else throw error("Dentro de una clase solo se permiten 'var', 'let' y 'func'")
            eatOp(";")
        }
        expectOp("}")
        return ClassDecl(name, superName, fields, methods, line)
    }

    private fun expression(): Expr {
        enter()
        return assignment().also { nesting-- }
    }

    private fun assignment(): Expr {
        val left = binary(0)
        if (cur.kind == T.OP && cur.value in ASSIGN) {
            val t = next()
            if (left !is Expr.Ident && left !is Expr.Member && left !is Expr.Index) throw error("Destino de asignación inválido", t, "P005")
            enter()
            val value = assignment()
            nesting--
            return Expr.Assign(left, t.value as String, value, t.line, t.column)
        }
        return left
    }

    private fun binary(index: Int): Expr {
        if (index == LEVELS.size) return unary()
        val level = LEVELS[index]
        var left = binary(index + 1)
        var length = 0
        while ((cur.kind == T.OP && cur.value in level.ops) || (cur.kind == T.KEYWORD && cur.value in level.words)) {
            val t = next()
            val right = binary(index + 1)
            if (level.kind == 'r') return Expr.Range(left, right, t.line, t.column)
            if (++length > 2000) throw error("Expresión demasiado larga", t)
            val op = when (val v = t.value as String) { "or" -> "||"; "and" -> "&&"; else -> v }
            left = if (level.kind == 'l') Expr.Logical(op, left, right, t.line, t.column)
            else Expr.Binary(op, left, right, t.line, t.column)
        }
        return left
    }

    private fun unary(): Expr {
        if (isOp("-") || isOp("!") || isKw("not")) {
            val t = next()
            enter()
            val operand = unary()
            nesting--
            return Expr.Unary(if (t.value == "not") "!" else t.value as String, operand, t.line, t.column)
        }
        return postfix()
    }

    private fun arguments(): List<Expr> {
        val out = ArrayList<Expr>()
        if (!isOp(")")) {
            do out.add(expression()) while (eatOp(","))
        }
        expectOp(")")
        return out
    }

    private fun postfix(): Expr {
        var e = primary()
        var length = 0
        while (true) {
            if (++length > 500) throw error("Expresión demasiado larga")
            if (isOp("(") && !cur.newlineBefore) {
                val t = next()
                e = Expr.Call(e, arguments(), t.line, t.column)
            } else if (isOp("[") && !cur.newlineBefore) {
                val t = next()
                val index = expression()
                expectOp("]")
                e = Expr.Index(e, index, t.line, t.column)
            } else if (isOp(".")) {
                val t = next()
                e = Expr.Member(e, memberName(), t.line, t.column)
            } else return e
        }
    }

    private fun primary(): Expr {
        val t = next()
        val l = t.line
        val c = t.column
        when (t.kind) {
            T.INT, T.FLOAT, T.STRING -> return Expr.Lit(t.value, l, c)
            T.IDENT -> return Expr.Ident(t.value as String, l, c)
            T.KEYWORD -> when (t.value) {
                "true" -> return Expr.Lit(true, l, c)
                "false" -> return Expr.Lit(false, l, c)
                "null" -> return Expr.Lit(null, l, c)
                "self" -> return Expr.Self(l, c)
                "super" -> return Expr.Super(l, c)
                "new" -> {
                    var name = ident()
                    while (eatOp(".")) name += "." + ident()
                    expectOp("(")
                    return Expr.New(name, arguments(), l, c)
                }
                "func" -> {
                    val params = params()
                    if (eatOp("->")) typeRef()
                    return Expr.Lambda(params, block(), l, c)
                }
            }
            T.OP -> when (t.value) {
                "(" -> { val e = expression(); expectOp(")"); return e }
                "[" -> {
                    val items = ArrayList<Expr>()
                    while (!isOp("]")) { items.add(expression()); if (!eatOp(",")) break }
                    expectOp("]")
                    return Expr.Arr(items, l, c)
                }
                "{" -> {
                    val pairs = ArrayList<Pair<Expr, Expr>>()
                    while (!isOp("}")) {
                        val key = expression()
                        expectOp(":")
                        pairs.add(key to expression())
                        if (!eatOp(",")) break
                    }
                    expectOp("}")
                    return Expr.Dict(pairs, l, c)
                }
            }
            T.EOF -> {}
        }
        throw error("Expresión inesperada: ${if (t.kind == T.EOF) "fin de archivo" else "'${t.value}'"}", t)
    }
}
