package com.cynaxia.cyn

private val BUILTIN_MODULES = listOf("cyn.core", "cyn.math", "cyn.collections", "cyn.events", "cyn.time")

/** Límites de ejecución (especificación §15). */
data class Limits(
    val maxSteps: Long = 50_000_000,
    val maxCallDepth: Int = 200,
    val maxSeconds: Double = 30.0,
    val maxArray: Int = 5_000_000,
    val maxString: Int = 10_000_000,
)

internal class Binding(var value: Any?, val mutable: Boolean, val type: TypeRef?)

internal class Env(val parent: Env?, val selfObj: Instance? = null, val owner: ClassDef? = null) {
    val vars = HashMap<String, Binding>(4)
    fun define(name: String, value: Any?, mutable: Boolean = true, type: TypeRef? = null) {
        vars[name] = Binding(value, mutable, type)
    }
}

internal sealed class Signal {
    object Break : Signal()
    object Continue : Signal()
    class Return(val value: Any?) : Signal()
}

/** Intérprete de árbol. Una instancia no es segura entre hilos. */
class Interpreter(
    val output: (String) -> Unit = ::println,
    val limits: Limits = Limits(),
    private val moduleLoader: ((List<String>) -> Program?)? = null,
) {
    var file = "<input>"
        private set
    internal val globals = Env(null)
    internal val classes = HashMap<String, ClassDef>()
    internal val handlers = HashMap<String, MutableList<Func>>()
    private val loaded = HashSet<String>()
    private var steps = 0L
    private var depth = 0
    private var deadline = Long.MAX_VALUE

    init { install(this) }

    private fun resetBudget() {
        steps = 0
        depth = 0
        deadline = System.nanoTime() + (limits.maxSeconds * 1e9).toLong()
    }

    fun run(program: Program) {
        resetBudget()
        file = program.file
        guard {
            hoistTop(program.statements)
            for (s in program.statements) {
                if (execute(s, globals) != null) throw error(s.line, s.column, "R010", "Salto fuera de un bucle")
            }
        }
    }

    /** Llama a una función global del script con un presupuesto de ejecución nuevo. */
    internal fun invoke(name: String, args: List<Any?>): Any? {
        val target = globals.vars[name]?.value
        if (target !is Func && target !is ClassDef) throw CynError("R001", "Función no definida: '$name'", file)
        resetBudget()
        return guard { call(target, args) }
    }

    internal fun defineNative(name: String, fn: Native) = globals.define(name, Func(name, native = fn), false)

    private fun <R> guard(action: () -> R): R = try {
        action()
    } catch (t: CynThrown) {
        val text = try { display(t.value) } catch (e: StackOverflowError) { null }
        throw CynError("R200", "Error no capturado: ${text ?: "<valor demasiado grande>"}", file, t.line, 1)
    } catch (e: StackOverflowError) {
        throw CynError("R902", "Desbordamiento de pila", file)
    } catch (e: OutOfMemoryError) {
        throw CynError("R903", "Memoria agotada", file)
    }

    internal fun error(line: Int, column: Int, code: String, message: String) = CynError(code, message, file, line, column)

    private fun tick(line: Int, column: Int) {
        if (++steps > limits.maxSteps) throw error(line, column, "R900", "Límite de pasos excedido: posible bucle infinito")
        if (steps and 0x3FF == 0L && System.nanoTime() > deadline) throw error(line, column, "R901", "Límite de tiempo excedido")
    }

    internal fun checkString(length: Long, line: Int = 0, column: Int = 0) {
        if (length > limits.maxString) throw error(line, column, "R904", "Cadena demasiado grande")
    }

    internal fun checkArray(length: Long, line: Int = 0, column: Int = 0) {
        if (length > limits.maxArray) throw error(line, column, "R903", "Array demasiado grande")
    }

    internal fun text(v: Any?, line: Int = 0): String {
        if (v is String) return v
        val out = display(v, limits.maxString) ?: throw error(line, 0, "R904", "Cadena demasiado grande")
        if (System.nanoTime() > deadline) throw error(line, 0, "R901", "Límite de tiempo excedido")
        return out
    }

    // -- tipos
    private fun matches(v: Any?, t: TypeRef): Boolean {
        val name = t.name
        if (v == null) return t.optional || name == "Any" || name == "Null"
        return when (name) {
            "Any" -> true
            "Int" -> v is Long
            "Float" -> isNumber(v)
            "Bool" -> v is Boolean
            "String" -> v is String
            "Array" -> v is List<*>
            "Dict" -> v is CDict
            "Func", "Function" -> v is Func
            "Void" -> false
            else -> {
                val cls = classes[name]
                when {
                    v is Instance && cls != null -> v.cls.isSubclass(cls)
                    v is Module -> v.name == name || cls == null
                    else -> cls == null
                }
            }
        }
    }

    private fun coerce(v: Any?, t: TypeRef?, context: String, line: Int): Any? {
        if (t == null) return v
        if (!matches(v, t)) throw error(line, 0, "R030", "Tipo incorrecto en $context: se esperaba ${t.text} y se recibió ${typeName(v)}")
        return if (t.name == "Float" && v is Long) v.toDouble() else v
    }

    // -- clases
    private fun declareClass(d: ClassDecl) {
        if (d.name in classes && d.name in globals.vars) throw error(d.line, 0, "R040", "Clase ya definida: ${d.name}")
        val superclass = d.superName?.let { classes[it] ?: throw error(d.line, 0, "R041", "Clase base desconocida: $it") }
        val cls = ClassDef(d.name, superclass)
        cls.fields = d.fields
        d.fields.filter { it.isPrivate }.forEach { cls.privateNames.add(it.name) }
        for (m in d.methods) {
            val f = Func(m.name, m.params, m.ret, m.body, globals, cls)
            (if (m.isStatic) cls.statics else cls.methods)[m.name] = f
            if (m.isPrivate) cls.privateNames.add(m.name)
        }
        classes[cls.name] = cls
        globals.define(cls.name, cls, false)
    }

    private fun instantiate(cls: ClassDef, args: List<Any?>, line: Int): Instance {
        val instance = Instance(cls)
        for (k in cls.chain()) {
            val env = Env(globals, instance, k)
            for (f in k.fields) {
                val value = f.value?.let { evaluate(it, env) }
                f.type?.let { instance.fieldTypes[f.name] = it }
                if (!f.mutable) instance.immutable.add(f.name)
                instance.fields[f.name] = coerce(value, f.type, "campo '${f.name}'", f.line)
            }
        }
        val init = cls.findMethod("init")
        if (init != null) callFunc(init, args, instance, line)
        else if (args.isNotEmpty()) throw error(line, 0, "R020", "La clase ${cls.name} no define 'init' y recibió argumentos")
        return instance
    }

    // -- nombres
    private fun lookup(name: String, start: Env, line: Int, column: Int): Any? {
        var env: Env? = start
        while (env != null) {
            env.vars[name]?.let { return it.value }
            val self = env.selfObj
            if (self != null) {
                if (name in self.fields) return self.fields[name]
                self.cls.findMethod(name)?.let { return it.bind(self) }
            }
            env = env.parent
        }
        throw error(line, column, "R001", "Variable no definida: '$name'")
    }

    private fun assignName(name: String, value: Any?, start: Env, e: Expr) {
        var env: Env? = start
        while (env != null) {
            val binding = env.vars[name]
            if (binding != null) {
                if (!binding.mutable) throw error(e.line, e.column, "R002", "No se puede reasignar la constante '$name'")
                binding.value = coerce(value, binding.type, "variable '$name'", e.line)
                return
            }
            val self = env.selfObj
            if (self != null && name in self.fields) { setField(self, name, value, e); return }
            env = env.parent
        }
        throw error(e.line, e.column, "R001", "Variable no definida: '$name'")
    }

    private fun setField(obj: Instance, name: String, value: Any?, e: Expr) {
        if (name in obj.immutable) throw error(e.line, e.column, "R002", "El campo '$name' es inmutable")
        if (name !in obj.fields) throw error(e.line, e.column, "R004", "${obj.cls.name} no tiene el campo '$name'")
        obj.fields[name] = coerce(value, obj.fieldTypes[name], "campo '$name'", e.line)
    }

    // -- sentencias
    private fun hoistTop(statements: List<Stmt>) {
        for (s in statements) if (s is Stmt.Class) declareClass(s.decl)
        hoistFuncs(statements, globals)
    }

    private fun declare(d: FuncDecl, env: Env) = env.define(d.name, Func(d.name, d.params, d.ret, d.body, env), false)

    private fun hoistFuncs(statements: List<Stmt>, env: Env) {
        for (s in statements) if (s is Stmt.Function) declare(s.decl, env)
    }

    private fun block(statements: List<Stmt>, env: Env): Signal? {
        val inner = Env(env)
        hoistFuncs(statements, inner)
        for (s in statements) execute(s, inner)?.let { return it }
        return null
    }

    private fun execute(s: Stmt, env: Env): Signal? {
        tick(s.line, s.column)
        when (s) {
            is Stmt.Expression -> evaluate(s.expr, env)
            is Stmt.Var -> {
                val value = s.value?.let { evaluate(it, env) }
                env.define(s.name, coerce(value, s.type, "variable '${s.name}'", s.line), s.mutable, s.type)
            }
            is Stmt.If -> {
                if (truthy(evaluate(s.cond, env))) return block(s.then, env)
                if (s.otherwise != null) return block(s.otherwise, env)
            }
            is Stmt.Return -> return Signal.Return(s.value?.let { evaluate(it, env) })
            is Stmt.While -> while (truthy(evaluate(s.cond, env))) {
                val signal = block(s.body, env)
                if (signal == Signal.Break) break
                if (signal is Signal.Return) return signal
                tick(s.line, s.column)
            }
            is Stmt.For -> return forLoop(s, env)
            is Stmt.Block -> return block(s.body, env)
            is Stmt.Break -> return Signal.Break
            is Stmt.Continue -> return Signal.Continue
            is Stmt.Function -> if (s.decl.name !in env.vars) declare(s.decl, env)
            is Stmt.Class -> if (env !== globals || s.decl.name !in classes) declareClass(s.decl)
            is Stmt.Try -> return tryStatement(s, env)
            is Stmt.Throw -> throw CynThrown(evaluate(s.value, env), s.line)
            is Stmt.Emit -> emit(s.name, s.args.map { evaluate(it, env) })
            is Stmt.On -> handlers.getOrPut(s.name) { ArrayList() }.add(Func(s.name, s.params, null, s.body, env))
            is Stmt.Import -> import(s)
        }
        return null
    }

    private fun forLoop(s: Stmt.For, env: Env): Signal? {
        val iterable = s.iterable
        val sequence: Sequence<Any?> = if (iterable is Expr.Range) {
            val lo = evaluate(iterable.from, env)
            val hi = evaluate(iterable.to, env)
            if (lo !is Long || hi !is Long) throw error(iterable.line, iterable.column, "R050", "El rango requiere enteros")
            (lo until hi).asSequence()
        } else {
            when (val coll = evaluate(iterable, env)) {
                is List<*> -> ArrayList(coll).asSequence()
                is CDict -> coll.keys().asSequence()
                is String -> graphemes(coll).asSequence()
                else -> throw error(iterable.line, iterable.column, "R051", "No se puede iterar sobre ${typeName(coll)}")
            }
        }
        for (value in sequence) {
            tick(s.line, s.column)
            val loopEnv = Env(env)
            loopEnv.define(s.name, value)
            val signal = block(s.body, loopEnv)
            if (signal == Signal.Break) break
            if (signal is Signal.Return) return signal
        }
        return null
    }

    private fun tryStatement(s: Stmt.Try, env: Env): Signal? {
        val result: Signal?
        try {
            result = try {
                block(s.body, env)
            } catch (t: CynThrown) {
                catch(s, s.catchBody ?: throw t, t.value, env)
            } catch (e: CynError) {
                if (e.code == "R900" || e.code == "R901") throw e
                catch(s, s.catchBody ?: throw e, e.detail, env)
            }
        } catch (e: RuntimeException) {
            if (e is CynError || e is CynThrown) s.finallyBody?.let { block(it, env) }
            throw e
        }
        s.finallyBody?.let { body -> block(body, env)?.let { return it } }
        return result
    }

    private fun catch(s: Stmt.Try, body: List<Stmt>, value: Any?, env: Env): Signal? {
        val inner = Env(env)
        s.name?.let { inner.define(it, value) }
        return block(body, inner)
    }

    private fun import(s: Stmt.Import) {
        val key = s.path.joinToString(".")
        if (BUILTIN_MODULES.any { key == it || key.startsWith("$it.") } || key in loaded) return
        val program = moduleLoader?.invoke(s.path) ?: throw error(s.line, s.column, "R060", "Módulo no encontrado: $key")
        loaded.add(key)
        val previous = file
        file = program.file
        try {
            hoistTop(program.statements)
            program.statements.forEach { execute(it, globals) }
        } finally {
            file = previous
        }
    }

    // -- llamadas
    internal fun emit(name: String, args: List<Any?>) {
        handlers[name]?.toList()?.forEach { call(it, args) }
    }

    internal fun call(f: Any?, args: List<Any?>, line: Int = 0, column: Int = 0): Any? = when (f) {
        is Func -> callFunc(f, args, f.bound, line)
        is ClassDef -> instantiate(f, args, line)
        else -> throw error(line, column, "R070", "${typeName(f)} no es invocable")
    }

    private fun callFunc(f: Func, args: List<Any?>, bound: Instance?, line: Int): Any? {
        f.native?.let { return it(this, args) }
        depth++
        try {
            if (depth > limits.maxCallDepth) throw error(line, 0, "R902", "Desbordamiento de pila")
            val required = f.params.count { it.default == null }
            if (args.size < required || args.size > f.params.size)
                throw error(line, 0, "R071", "'${f.name}' recibió ${args.size} argumento(s)")
            val env = Env(f.env, bound, f.owner)
            f.params.forEachIndexed { i, p ->
                val value = if (i < args.size) args[i] else evaluate(p.default!!, env)
                env.define(p.name, coerce(value, p.type, "parámetro '${p.name}' de ${f.name}", line), true, p.type)
            }
            hoistFuncs(f.body, env)
            var result: Any? = null
            for (s in f.body) {
                val signal = execute(s, env)
                if (signal is Signal.Return) { result = signal.value; break }
            }
            return if (f.ret != null && f.ret.name != "Void") coerce(result, f.ret, "retorno de ${f.name}", line) else result
        } finally {
            depth--
        }
    }

    // -- expresiones
    private fun evaluate(e: Expr, env: Env): Any? {
        tick(e.line, e.column)
        return when (e) {
            is Expr.Lit -> e.value
            is Expr.Ident -> lookup(e.name, env, e.line, e.column)
            is Expr.Binary -> binary(e.op, evaluate(e.left, env), evaluate(e.right, env), e)
            is Expr.Call -> evalCall(e, env)
            is Expr.Member -> member(evaluate(e.target, env), e.name, e.target is Expr.Self, e)
            is Expr.Assign -> assign(e, env)
            is Expr.Index -> index(evaluate(e.target, env), evaluate(e.index, env), e)
            is Expr.Logical -> {
                val left = evaluate(e.left, env)
                when (e.op) {
                    "&&" -> if (truthy(left)) evaluate(e.right, env) else left
                    "||" -> if (truthy(left)) left else evaluate(e.right, env)
                    else -> left ?: evaluate(e.right, env)
                }
            }
            is Expr.Unary -> {
                val v = evaluate(e.operand, env)
                when {
                    e.op == "!" -> !truthy(v)
                    v is Double -> -v
                    v is Long -> if (v == Long.MIN_VALUE) throw overflow(e) else -v
                    else -> throw error(e.line, e.column, "R080", "No se puede negar ${typeName(v)}")
                }
            }
            is Expr.Arr -> e.items.mapTo(ArrayList<Any?>()) { evaluate(it, env) }
            is Expr.Dict -> CDict().also { d ->
                for ((key, value) in e.pairs) {
                    val k = dictKey(evaluate(key, env), e.line, e.column)
                    d.set(k, evaluate(value, env))
                }
            }
            is Expr.Range -> {
                val lo = evaluate(e.from, env)
                val hi = evaluate(e.to, env)
                if (lo !is Long || hi !is Long) throw error(e.line, e.column, "R050", "El rango requiere enteros")
                if (hi > lo && (hi - lo < 0 || hi - lo > limits.maxArray)) throw error(e.line, e.column, "R903", "Rango demasiado grande")
                (lo until hi).mapTo(ArrayList<Any?>()) { it }
            }
            is Expr.Lambda -> Func("<lambda>", e.params, null, e.body, env)
            is Expr.New -> {
                val cls = classes[e.name] ?: throw error(e.line, e.column, "R042", "Clase desconocida: ${e.name}")
                instantiate(cls, e.args.map { evaluate(it, env) }, e.line)
            }
            is Expr.Self -> generateSequence(env) { it.parent }.firstNotNullOfOrNull { it.selfObj }
                ?: throw error(e.line, e.column, "R003", "'self' no está disponible aquí")
            is Expr.Super -> throw error(e.line, e.column, "R003", "'super' debe usarse como super.metodo(...)")
        }
    }

    internal fun dictKey(v: Any?, line: Int, column: Int = 0): Any = when {
        v is Long || v is String || v is Boolean -> v
        v is Double && v.isFinite() && v == Math.floor(v) -> v.toLong()
        else -> throw error(line, column, "R081", "Clave de diccionario inválida: ${typeName(v)}")
    }

    private fun evalCall(e: Expr.Call, env: Env): Any? {
        val callee = e.callee
        if (callee is Expr.Member && callee.target is Expr.Super) {
            val scope = generateSequence(env) { it.parent }.firstOrNull { it.selfObj != null }
            val superclass = scope?.owner?.superclass ?: throw error(e.line, e.column, "R003", "'super' no disponible aquí")
            val args = e.args.map { evaluate(it, env) }
            val method = superclass.findMethod(callee.name)
            if (method != null) return callFunc(method, args, scope.selfObj, e.line)
            if (callee.name == "init") return null
            throw error(e.line, e.column, "R004", "La clase base no tiene el método '${callee.name}'")
        }
        val f = evaluate(callee, env)
        return call(f, e.args.map { evaluate(it, env) }, e.line, e.column)
    }

    private fun member(target: Any?, name: String, viaSelf: Boolean, e: Expr): Any? {
        when (target) {
            is Instance -> {
                if (!viaSelf && target.cls.isPrivate(name)) throw error(e.line, e.column, "R005", "'$name' es privado en ${target.cls.name}")
                if (name in target.fields) return target.fields[name]
                target.cls.findMethod(name)?.let { return it.bind(target) }
            }
            is ClassDef -> {
                target.findStatic(name)?.let { return it }
                if (name == "name") return target.name
            }
            is Module -> if (name in target.members) return target.members[name]
            null -> throw error(e.line, e.column, "R006", "Acceso a '$name' sobre null")
            else -> builtinMember(this, target, name, e.line, e.column).let { if (it !== Missing) return it }
        }
        throw error(e.line, e.column, "R004", "${typeName(target)} no tiene el miembro '$name'")
    }

    private fun index(target: Any?, index: Any?, e: Expr): Any? {
        if (target is CDict) return target.get(dictKey(index, e.line, e.column))
        if ((target is List<*> || target is String) && index is Long) {
            val items = if (target is String) graphemes(target) else target as List<*>
            if (index >= 0 && index < items.size) return items[index.toInt()]
            throw error(e.line, e.column, "R082", "Índice $index fuera de rango (tamaño ${items.size})")
        }
        throw error(e.line, e.column, "R083", "No se puede indexar ${typeName(target)} con ${typeName(index)}")
    }

    @Suppress("UNCHECKED_CAST")
    private fun assign(e: Expr.Assign, env: Env): Any? {
        val op = e.op
        fun combine(old: Any?): Any? {
            val value = evaluate(e.value, env)
            return if (op == "=") value else binary(op.dropLast(1), old, value, e)
        }
        return when (val target = e.target) {
            is Expr.Ident -> {
                val value = combine(if (op == "=") null else lookup(target.name, env, e.line, e.column))
                assignName(target.name, value, env, e)
                value
            }
            is Expr.Member -> {
                val obj = evaluate(target.target, env)
                val viaSelf = target.target is Expr.Self
                if (obj !is Instance) throw error(e.line, e.column, "R007", "No se puede asignar a un miembro de ${typeName(obj)}")
                if (!viaSelf && obj.cls.isPrivate(target.name))
                    throw error(e.line, e.column, "R005", "'${target.name}' es privado en ${obj.cls.name}")
                val value = combine(if (op == "=") null else member(obj, target.name, viaSelf, e))
                setField(obj, target.name, value, e)
                value
            }
            is Expr.Index -> {
                val coll = evaluate(target.target, env)
                val index = evaluate(target.index, env)
                when (coll) {
                    is MutableList<*> -> {
                        val list = coll as MutableList<Any?>
                        if (index !is Long || index < 0 || index >= list.size) throw error(e.line, e.column, "R082", "Índice fuera de rango")
                        val value = combine(list[index.toInt()])
                        if (index >= list.size) throw error(e.line, e.column, "R082", "Índice fuera de rango")
                        list[index.toInt()] = value
                        value
                    }
                    is CDict -> {
                        val key = dictKey(index, e.line, e.column)
                        val value = combine(coll.get(key))
                        coll.set(key, value)
                        value
                    }
                    else -> throw error(e.line, e.column, "R083", "No se puede asignar por índice en ${typeName(coll)}")
                }
            }
            else -> throw error(e.line, e.column, "P005", "Destino de asignación inválido")
        }
    }

    private fun overflow(e: Expr) = error(e.line, e.column, "R084", "Desbordamiento de entero")

    private fun binary(op: String, a: Any?, b: Any?, e: Expr): Any? {
        if (op == "==") return equal(a, b)
        if (op == "!=") return !equal(a, b)
        fun bad() = error(e.line, e.column, "R080", "Operador '$op' no aplicable a ${typeName(a)} y ${typeName(b)}")
        fun zero() = error(e.line, e.column, "R085", "División por cero")
        fun ordered(order: Int): Boolean = when (op) {
            "<" -> order < 0
            ">" -> order > 0
            "<=" -> order <= 0
            ">=" -> order >= 0
            else -> throw bad()
        }
        if (a is Long && b is Long) {
            return try {
                when (op) {
                    "+" -> Math.addExact(a, b)
                    "-" -> Math.subtractExact(a, b)
                    "*" -> Math.multiplyExact(a, b)
                    "/" -> if (b == 0L) throw zero() else if (a == Long.MIN_VALUE && b == -1L) throw overflow(e) else a / b
                    "%" -> if (b == 0L) throw zero() else a % b
                    else -> ordered(a.compareTo(b))
                }
            } catch (x: ArithmeticException) {
                throw overflow(e)
            }
        }
        if (op == "+" && (a is String || b is String)) {
            val left = text(a, e.line)
            val right = text(b, e.line)
            checkString(left.length.toLong() + right.length, e.line, e.column)
            return left + right
        }
        if (a is String && b is String) return ordered(compareText(a, b))
        if (a is List<*> && b is List<*> && op == "+") {
            checkArray(a.size.toLong() + b.size, e.line, e.column)
            return ArrayList<Any?>(a).apply { addAll(b) }
        }
        if (isNumber(a) && isNumber(b)) {
            val x = num(a)
            val y = num(b)
            return when (op) {
                "+" -> x + y
                "-" -> x - y
                "*" -> x * y
                "/" -> if (y == 0.0) throw zero() else x / y
                "%" -> if (y == 0.0) throw zero() else x % y
                "<" -> x < y
                ">" -> x > y
                "<=" -> x <= y
                ">=" -> x >= y
                else -> throw bad()
            }
        }
        throw bad()
    }
}
