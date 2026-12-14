package com.cynaxia.cyn

internal val DEFAULT_GLOBALS =
    "print str int float type len abs floor ceil round sqrt max min clamp instanceOf assert Math Events".split(" ").toSet()
internal val DEFAULT_TYPES = "Int Float Bool String Array Dict Any Func Function Void Null".split(" ").toSet()

/** Comprobaciones estáticas (especificación §14). */
class Checker(knownGlobals: Set<String> = emptySet()) {
    private val globals = HashSet(DEFAULT_GLOBALS + knownGlobals)
    private val types = HashSet(DEFAULT_TYPES)
    private val classMembers = HashMap<String, Set<String>>()
    private val classSupers = HashMap<String, String>()
    private val diags = ArrayList<CynError>()
    private val scopes = ArrayList<HashMap<String, Boolean>>()
    private var file = "<input>"
    private var inLoop = 0
    private var inFunc = 0
    private var currentClass: String? = null

    fun check(program: Program): List<CynError> {
        file = program.file
        diags.clear(); scopes.clear(); scopes.add(HashMap())
        for (s in program.statements) {
            if (s is Stmt.Class) {
                val c = s.decl
                classMembers[c.name] = (c.fields.map { it.name } + c.methods.map { it.name }).toSet()
                c.superName?.let { classSupers[c.name] = it }
                types.add(c.name); globals.add(c.name)
            }
            if (s is Stmt.Function) scopes[0][s.decl.name] = false
        }
        program.statements.forEach(::stmt)
        return diags.toList()
    }

    private fun report(code: String, message: String, line: Int, column: Int = 1, severity: String = "error") {
        diags.add(CynError(code, message, file, line, column, severity))
    }

    private fun resolve(name: String): Boolean? {
        for (i in scopes.indices.reversed()) scopes[i][name]?.let { return it }
        return null
    }

    private fun memberOfSelf(name: String): Boolean {
        var current = currentClass
        val seen = HashSet<String>()
        while (current != null && seen.add(current)) {
            if (classMembers[current]?.contains(name) == true) return true
            current = classSupers[current]
        }
        return false
    }

    private fun checkType(t: TypeRef?, line: Int) {
        if (t == null) return
        if (t.name !in types && '.' !in t.name) report("S010", "Tipo desconocido: ${t.name}", line)
        t.args.forEach { checkType(it, line) }
    }

    private fun declare(name: String, mutable: Boolean, line: Int, column: Int) {
        if (scopes.size > 1 && name in scopes.last()) report("S020", "'$name' ya está declarado en este ámbito", line, column, "warning")
        scopes.last()[name] = mutable
    }

    private fun scoped(body: () -> Unit) {
        scopes.add(HashMap()); body(); scopes.removeAt(scopes.size - 1)
    }

    private fun hoist(body: List<Stmt>) {
        for (s in body) if (s is Stmt.Function) scopes.last()[s.decl.name] = false
    }

    private fun block(body: List<Stmt>) = scoped { hoist(body); body.forEach(::stmt) }

    private fun function(f: FuncDecl) {
        checkType(f.ret, f.line)
        inFunc++
        val savedLoop = inLoop
        inLoop = 0
        scoped {
            for (p in f.params) { checkType(p.type, p.line); p.default?.let(::expr); scopes.last()[p.name] = true }
            hoist(f.body)
            f.body.forEach(::stmt)
            val ret = f.ret
            if (ret != null && ret.name != "Void" && !alwaysReturns(f.body))
                report("S030", "'${f.name}' declara retorno ${ret.text} pero no siempre retorna", f.line, severity = "warning")
        }
        inFunc--
        inLoop = savedLoop
    }

    private fun alwaysReturns(body: List<Stmt>): Boolean = body.any { s ->
        when (s) {
            is Stmt.Return, is Stmt.Throw -> true
            is Stmt.If -> s.otherwise != null && alwaysReturns(s.then) && alwaysReturns(s.otherwise)
            is Stmt.Try -> (s.finallyBody != null && alwaysReturns(s.finallyBody)) ||
                (alwaysReturns(s.body) && (s.catchBody == null || alwaysReturns(s.catchBody)))
            else -> false
        }
    }

    private fun stmt(s: Stmt) {
        when (s) {
            is Stmt.Expression -> expr(s.expr)
            is Stmt.Throw -> expr(s.value)
            is Stmt.Var -> {
                checkType(s.type, s.line)
                s.value?.let { expr(it); literalType(it, s.type) }
                declare(s.name, s.mutable, s.line, s.column)
            }
            is Stmt.Block -> block(s.body)
            is Stmt.If -> { expr(s.cond); block(s.then); s.otherwise?.let(::block) }
            is Stmt.While -> { expr(s.cond); inLoop++; block(s.body); inLoop-- }
            is Stmt.For -> {
                expr(s.iterable)
                inLoop++
                scoped { scopes.last()[s.name] = true; block(s.body) }
                inLoop--
            }
            is Stmt.Return -> {
                if (inFunc == 0) report("S040", "'return' fuera de una función", s.line, s.column)
                s.value?.let(::expr)
            }
            is Stmt.Break -> if (inLoop == 0) report("S041", "'break' fuera de un bucle", s.line, s.column)
            is Stmt.Continue -> if (inLoop == 0) report("S041", "'continue' fuera de un bucle", s.line, s.column)
            is Stmt.Function -> function(s.decl)
            is Stmt.Class -> classDecl(s.decl)
            is Stmt.Import -> {}
            is Stmt.Try -> {
                block(s.body)
                s.catchBody?.let { body -> scoped { s.name?.let { scopes.last()[it] = true }; block(body) } }
                s.finallyBody?.let(::block)
            }
            is Stmt.Emit -> s.args.forEach(::expr)
            is Stmt.On -> {
                inFunc++
                scoped { for (p in s.params) scopes.last()[p.name] = true; block(s.body) }
                inFunc--
            }
        }
    }

    private fun literalType(v: Expr, t: TypeRef?) {
        if (t == null) return
        val actual = when (v) {
            is Expr.Lit -> when (v.value) {
                null -> {
                    if (!t.optional && t.name != "Any") report("S050", "null no es válido para el tipo ${t.text}", v.line, v.column)
                    return
                }
                is Boolean -> "Bool"
                is Long -> "Int"
                is Double -> "Float"
                else -> "String"
            }
            is Expr.Arr -> "Array"
            is Expr.Dict -> "Dict"
            else -> return
        }
        if (t.name == "Any" || t.name !in DEFAULT_TYPES) return
        if (actual != t.name && !(actual == "Int" && t.name == "Float"))
            report("S051", "Se esperaba ${t.text} pero el valor es $actual", v.line, v.column)
    }

    private fun classDecl(c: ClassDecl) {
        c.superName?.let { if (it !in types) report("S060", "Clase base desconocida: $it", c.line) }
        if (c.superName == c.name) report("S061", "Una clase no puede heredar de sí misma", c.line)
        val seen = HashSet<String>()
        for (f in c.fields) {
            if (!seen.add(f.name)) report("S062", "Campo duplicado '${f.name}' en ${c.name}", f.line)
            checkType(f.type, f.line)
        }
        val methods = HashSet<String>()
        for (m in c.methods) if (!methods.add(m.name)) report("S063", "Método duplicado '${m.name}' en ${c.name}", m.line)
        val saved = currentClass
        currentClass = c.name
        for (f in c.fields) f.value?.let(::expr)
        c.methods.forEach(::function)
        currentClass = saved
    }

    private fun expr(e: Expr) {
        when (e) {
            is Expr.Lit -> {}
            is Expr.Self -> if (currentClass == null) report("S070", "'self' solo es válido dentro de una clase", e.line, e.column)
            is Expr.Super -> if (currentClass == null) report("S070", "'super' solo es válido dentro de una clase", e.line, e.column)
            is Expr.Ident -> if (resolve(e.name) == null && e.name !in globals && !memberOfSelf(e.name))
                report("S001", "Variable no definida: '${e.name}'", e.line, e.column)
            is Expr.Arr -> e.items.forEach(::expr)
            is Expr.Dict -> e.pairs.forEach { expr(it.first); expr(it.second) }
            is Expr.Unary -> expr(e.operand)
            is Expr.Binary -> { expr(e.left); expr(e.right) }
            is Expr.Logical -> { expr(e.left); expr(e.right) }
            is Expr.Range -> { expr(e.from); expr(e.to) }
            is Expr.Index -> { expr(e.target); expr(e.index) }
            is Expr.Assign -> {
                val target = e.target
                expr(e.value)
                if (target is Expr.Ident) {
                    val mutable = resolve(target.name)
                    if (mutable == false) report("S002", "No se puede reasignar la constante '${target.name}'", target.line, target.column)
                    else if (mutable == null && !memberOfSelf(target.name) && target.name !in globals)
                        report("S001", "Variable no definida: '${target.name}'", target.line, target.column)
                } else expr(target)
            }
            is Expr.Call -> { expr(e.callee); e.args.forEach(::expr) }
            is Expr.Member -> if (e.target !is Expr.Super) expr(e.target)
            is Expr.New -> {
                if (e.name !in types) report("S010", "Clase desconocida: ${e.name}", e.line, e.column)
                e.args.forEach(::expr)
            }
            is Expr.Lambda -> {
                inFunc++
                val savedLoop = inLoop
                inLoop = 0
                scoped { for (p in e.params) scopes.last()[p.name] = true; block(e.body) }
                inFunc--
                inLoop = savedLoop
            }
        }
    }
}
