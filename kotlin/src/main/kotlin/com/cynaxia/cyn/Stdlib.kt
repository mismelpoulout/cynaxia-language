package com.cynaxia.cyn

import java.util.Random

/** Marca de «este valor no tiene ese miembro» (null es un valor válido de CYN). */
internal object Missing

private val INT_TEXT = Regex("[+-]?[0-9]{1,19}")
private val FLOAT_TEXT = Regex("[+-]?(([0-9]+(\\.[0-9]*)?|\\.[0-9]+)([eE][+-]?[0-9]+)?|inf|infinity|nan)", RegexOption.IGNORE_CASE)

/** Mismos espacios que recorta la referencia. */
private fun isSpace(c: Char) = c in '\t'..'\r' || c == ' ' || c == '\u0085' || c == '\u00a0' || c == '\u1680' ||
    c in '\u2000'..'\u200a' || c == '\u2028' || c == '\u2029' || c == '\u202f' || c == '\u205f' || c == '\u3000'

private fun parseDouble(s: String): Double {
    val lower = s.lowercase()
    return when {
        lower.endsWith("inf") || lower.endsWith("infinity") -> if (lower.startsWith("-")) Double.NEGATIVE_INFINITY else Double.POSITIVE_INFINITY
        lower.endsWith("nan") -> Double.NaN
        else -> s.toDouble()
    }
}

private fun bad(i: Interpreter, fn: String, message: String, line: Int = 0) = i.error(line, 0, "R100", "$fn: $message")

private fun toLong(i: Interpreter, fn: String, x: Double): Long {
    if (!x.isFinite() || x <= -9.2e18 || x >= 9.2e18) throw bad(i, fn, "valor fuera de rango")
    return x.toLong()
}

private fun roundHalfAway(x: Double): Double {
    if (!x.isFinite()) return x
    var whole = Math.floor(Math.abs(x))
    if (Math.abs(x) - whole >= 0.5) whole += 1
    return Math.copySign(whole, x)
}

internal fun install(it: Interpreter) {
    fun native(name: String, arity: Int? = null, fn: Native) = it.defineNative(name) { i, a ->
        if (arity != null && a.size != arity) throw bad(i, name, "espera $arity argumento(s)")
        fn(i, a)
    }

    native("print") { i, a -> i.output(a.joinToString(" ") { x -> i.text(x) }); null }
    native("str", 1) { i, a -> i.text(a[0]) }
    native("type", 1) { _, a -> typeName(a[0]) }
    native("int", 1) { i, a ->
        val v = a[0]
        when {
            v is Long -> v
            v is Double -> toLong(i, "int", v)
            v is Boolean -> if (v) 1L else 0L
            v is String && INT_TEXT.matches(v.trim(::isSpace)) ->
                v.trim(::isSpace).toLongOrNull() ?: throw bad(i, "int", "fuera de rango")
            else -> throw bad(i, "int", "no se puede convertir ${typeName(v)}")
        }
    }
    native("float", 1) { i, a ->
        val v = a[0]
        when {
            isNumber(v) -> num(v)
            v is String && FLOAT_TEXT.matches(v.trim(::isSpace)) -> parseDouble(v.trim(::isSpace))
            else -> throw bad(i, "float", "no se puede convertir ${typeName(v)}")
        }
    }
    native("len", 1) { i, a ->
        when (val v = a[0]) {
            is String -> graphemes(v).size.toLong()
            is List<*> -> v.size.toLong()
            is CDict -> v.size.toLong()
            else -> throw bad(i, "len", "${typeName(v)} no tiene longitud")
        }
    }
    native("abs", 1) { i, a ->
        when (val v = a[0]) {
            is Long -> if (v == Long.MIN_VALUE) throw i.error(0, 0, "R084", "Desbordamiento de entero") else Math.abs(v)
            is Double -> Math.abs(v)
            else -> throw bad(i, "abs", "espera 1 número")
        }
    }
    fun rounding(name: String, fn: (Double) -> Double) = native(name, 1) { i, a ->
        when (val v = a[0]) {
            is Long -> v
            is Double -> toLong(i, name, fn(v))
            else -> throw bad(i, name, "espera 1 número")
        }
    }
    rounding("floor") { Math.floor(it) }
    rounding("ceil") { Math.ceil(it) }
    rounding("round", ::roundHalfAway)
    native("sqrt", 1) { i, a ->
        if (!isNumber(a[0]) || !(num(a[0]) >= 0)) throw bad(i, "sqrt", "espera un número >= 0")
        Math.sqrt(num(a[0]))
    }
    fun extreme(name: String, pick: (Double, Double) -> Boolean) = native(name) { i, a ->
        if (a.size < 2 || !a.all(::isNumber)) throw bad(i, name, "espera al menos 2 números")
        var best = a[0]
        for (v in a.drop(1)) if (pick(num(v), num(best))) best = v
        best
    }
    extreme("max") { x, y -> x > y }
    extreme("min") { x, y -> x < y }
    native("clamp", 3) { i, a ->
        if (!a.all(::isNumber)) throw bad(i, "clamp", "espera 3 números")
        val (v, lo, hi) = a
        if (v is Long && lo is Long && hi is Long) minOf(maxOf(v, lo), hi)
        else {
            val x = num(v)
            val low = num(lo)
            val high = num(hi)
            val floored = if (low > x) low else x
            if (high < floored) high else floored
        }
    }
    native("instanceOf", 2) { i, a ->
        val cls = a[1] as? ClassDef ?: throw bad(i, "instanceOf", "espera (objeto, Clase)")
        (a[0] as? Instance)?.cls?.isSubclass(cls) == true
    }
    native("assert") { i, a ->
        if (a.isEmpty()) throw bad(i, "assert", "espera una condición")
        if (!truthy(a[0])) throw CynThrown(if (a.size > 1) i.text(a[1]) else "Aserción fallida")
        null
    }
    it.globals.define("Math", mathModule(), false)
    it.globals.define("Events", eventsModule(), false)
}

private fun mathModule(): Module {
    val rng = Random(0x5EED)
    fun numeric(name: String, arity: Int, fn: (List<Double>) -> Double) = Func(name, native = { i, a ->
        if (a.size != arity || !a.all(::isNumber)) throw bad(i, "Math.$name", "espera $arity número(s)")
        fn(a.map(::num))
    })
    return Module("Math", mapOf(
        "pi" to Math.PI,
        "sin" to numeric("sin", 1) { Math.sin(it[0]) },
        "cos" to numeric("cos", 1) { Math.cos(it[0]) },
        "tan" to numeric("tan", 1) { Math.tan(it[0]) },
        "sqrt" to numeric("sqrt", 1) { Math.sqrt(it[0]) },
        "atan2" to numeric("atan2", 2) { Math.atan2(it[0], it[1]) },
        "pow" to numeric("pow", 2) { Math.pow(it[0], it[1]) },
        "lerp" to numeric("lerp", 3) { it[0] + (it[1] - it[0]) * it[2] },
        "random" to Func("random", native = { _, _ -> rng.nextDouble() }),
        "randomInt" to Func("randomInt", native = { i, a ->
            val lo = a.getOrNull(0)
            val hi = a.getOrNull(1)
            if (a.size != 2 || lo !is Long || hi !is Long || lo > hi) throw bad(i, "Math.randomInt", "espera dos enteros con lo <= hi")
            lo + Math.floorMod(rng.nextLong(), hi - lo + 1)
        }),
        "seed" to Func("seed", native = { _, a -> (a.firstOrNull() as? Long)?.let { rng.setSeed(it) }; null }),
    ))
}

private fun eventsModule() = Module("Events", mapOf(
    "on" to Func("on", native = { i, a ->
        val name = a.getOrNull(0)
        val handler = a.getOrNull(1)
        if (a.size != 2 || name !is String || handler !is Func) throw bad(i, "Events.on", "espera (nombre: String, manejador: Func)")
        i.handlers.getOrPut(name) { ArrayList() }.add(handler)
        null
    }),
    "emit" to Func("emit", native = { i, a ->
        val name = a.firstOrNull() as? String ?: throw bad(i, "Events.emit", "espera (nombre: String, ...args)")
        i.emit(name, a.drop(1))
        null
    }),
    "clear" to Func("clear", native = { i, _ -> i.handlers.clear(); null }),
))

/** Miembros de Array, String, Dict y Function. Devuelve [Missing] si no existe. */
@Suppress("UNCHECKED_CAST")
internal fun builtinMember(it: Interpreter, target: Any, name: String, line: Int, column: Int): Any? {
    fun method(arity: Int?, body: Native) = Func(name, native = { i, a ->
        if (arity != null && a.size != arity) throw i.error(line, column, "R100", "$name espera $arity argumento(s)")
        body(i, a)
    })
    fun outOfRange() = it.error(line, column, "R082", "Índice fuera de rango")

    return when (target) {
        is MutableList<*> -> {
            val arr = target as MutableList<Any?>
            when (name) {
                "length", "count" -> arr.size.toLong()
                "isEmpty" -> arr.isEmpty()
                "first" -> arr.firstOrNull()
                "last" -> arr.lastOrNull()
                "push" -> method(1) { i, a -> i.checkArray(arr.size + 1L, line, column); arr.add(a[0]); null }
                "pop" -> method(null) { _, _ -> if (arr.isEmpty()) null else arr.removeAt(arr.size - 1) }
                "contains" -> method(1) { _, a -> arr.any { x -> equal(x, a[0]) } }
                "indexOf" -> method(1) { _, a -> arr.indexOfFirst { x -> equal(x, a[0]) }.toLong() }
                "removeAt" -> method(1) { _, a ->
                    val n = a[0] as? Long ?: throw outOfRange()
                    if (n < 0 || n >= arr.size) throw outOfRange()
                    arr.removeAt(n.toInt())
                }
                "insert" -> method(2) { i, a ->
                    val n = a[0] as? Long ?: throw outOfRange()
                    if (n < 0 || n > arr.size) throw outOfRange()
                    i.checkArray(arr.size + 1L, line, column)
                    arr.add(n.toInt(), a[1])
                    null
                }
                "clear" -> method(null) { _, _ -> arr.clear(); null }
                "join" -> method(null) { i, a ->
                    val separator = if (a.isEmpty()) "" else i.text(a[0])
                    val out = StringBuilder()
                    arr.forEachIndexed { n, x ->
                        val part = i.text(x)
                        i.checkString(out.length.toLong() + part.length + if (n > 0) separator.length else 0, line, column)
                        if (n > 0) out.append(separator)
                        out.append(part)
                    }
                    out.toString()
                }
                "map" -> method(1) { i, a -> ArrayList(arr).mapTo(ArrayList<Any?>()) { x -> i.call(a[0], listOf(x)) } }
                "filter" -> method(1) { i, a -> ArrayList(arr).filterTo(ArrayList<Any?>()) { x -> truthy(i.call(a[0], listOf(x))) } }
                "each" -> method(1) { i, a -> ArrayList(arr).forEach { x -> i.call(a[0], listOf(x)) }; null }
                "reverse" -> method(null) { _, _ -> ArrayList(arr.asReversed()) }
                "sort" -> method(null) { i, a ->
                    fun less(x: Any?, y: Any?): Boolean = when {
                        a.isNotEmpty() -> truthy(i.call(a[0], listOf(x, y)))
                        x is Long && y is Long -> x < y
                        isNumber(x) && isNumber(y) -> num(x) < num(y)
                        x is String && y is String -> compareText(x, y) < 0
                        else -> throw i.error(line, column, "R100", "sort requiere valores comparables")
                    }
                    mergeSort(ArrayList(arr), ::less)
                }
                else -> Missing
            }
        }
        is String -> {
            val s: String = target
            when (name) {
                "length", "count" -> graphemes(s).size.toLong()
                "upper", "lower" -> method(null) { i, _ ->
                    val result = if (name == "upper") s.uppercase() else s.lowercase()
                    i.checkString(result.length.toLong(), line, column)
                    result
                }
                "trim" -> method(null) { _, _ -> s.trim(::isSpace) }
                "contains" -> method(1) { i, a -> val x = i.text(a[0]); x.isNotEmpty() && s.contains(x) }
                "startsWith" -> method(1) { i, a -> s.startsWith(i.text(a[0])) }
                "endsWith" -> method(1) { i, a -> s.endsWith(i.text(a[0])) }
                "replace" -> method(2) { i, a ->
                    val old = i.text(a[0])
                    val new = i.text(a[1])
                    if (old.isEmpty()) s else {
                        var count = 0L
                        var at = s.indexOf(old)
                        while (at >= 0) { count++; at = s.indexOf(old, at + old.length) }
                        i.checkString(s.length + count * (new.length - old.length), line, column)
                        s.replace(old, new)
                    }
                }
                "split" -> method(1) { i, a ->
                    val separator = i.text(a[0])
                    val parts = if (separator.isEmpty()) graphemes(s) else s.split(separator)
                    i.checkArray(parts.size.toLong(), line, column)
                    ArrayList<Any?>(parts)
                }
                "substring" -> method(2) { i, a ->
                    val chars = graphemes(s)
                    val lo = a[0] as? Long
                    val hi = a[1] as? Long
                    if (lo == null || hi == null || lo < 0 || hi < lo || hi > chars.size)
                        throw i.error(line, column, "R082", "Rango de substring inválido")
                    chars.subList(lo.toInt(), hi.toInt()).joinToString("")
                }
                else -> Missing
            }
        }
        is CDict -> {
            val d: CDict = target
            when (name) {
                "count", "length" -> d.size.toLong()
                "keys" -> method(null) { _, _ -> d.keys() }
                "values" -> method(null) { _, _ -> d.values() }
                "has" -> method(1) { i, a -> d.has(i.dictKey(a[0], line, column)) }
                "remove" -> method(1) { i, a -> d.remove(i.dictKey(a[0], line, column)) }
                else -> Missing
            }
        }
        is Func -> if (name == "name") target.name else Missing
        else -> Missing
    }
}

/** Orden estable propio: admite comparadores incoherentes sin lanzar excepciones de la JVM. */
private fun mergeSort(items: ArrayList<Any?>, less: (Any?, Any?) -> Boolean): ArrayList<Any?> {
    if (items.size < 2) return items
    val half = items.size / 2
    val left = mergeSort(ArrayList(items.subList(0, half)), less)
    val right = mergeSort(ArrayList(items.subList(half, items.size)), less)
    val out = ArrayList<Any?>(items.size)
    var l = 0
    var r = 0
    while (l < left.size && r < right.size) out.add(if (less(right[r], left[l])) right[r++] else left[l++])
    while (l < left.size) out.add(left[l++])
    while (r < right.size) out.add(right[r++])
    return out
}
