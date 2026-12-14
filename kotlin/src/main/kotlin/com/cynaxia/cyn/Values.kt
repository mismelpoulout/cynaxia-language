package com.cynaxia.cyn

import java.math.BigDecimal
import java.math.MathContext
import java.text.Normalizer

// Null, Bool, Int, Float y String son null, Boolean, Long, Double y String. Array es MutableList<Any?>.

internal fun nfc(s: String): String = if (s.all { it.code < 0x80 }) s else Normalizer.normalize(s, Normalizer.Form.NFC)

/** Diccionario con orden de inserción. Las claves 1 y true son distintas. */
internal class CDict {
    val data = LinkedHashMap<Any, Pair<Any, Any?>>()
    private fun slot(key: Any): Any = if (key is String) nfc(key) else key
    fun get(key: Any): Any? = data[slot(key)]?.second
    fun set(key: Any, value: Any?) {
        val s = slot(key)
        data[s] = (data[s]?.first ?: key) to value
    }
    fun has(key: Any) = data.containsKey(slot(key))
    fun remove(key: Any): Any? = data.remove(slot(key))?.second
    fun keys(): MutableList<Any?> = data.values.mapTo(ArrayList()) { it.first }
    fun values(): MutableList<Any?> = data.values.mapTo(ArrayList()) { it.second }
    val size: Int get() = data.size
}

internal typealias Native = (Interpreter, List<Any?>) -> Any?

internal class Func(
    val name: String,
    val params: List<Param> = emptyList(),
    val ret: TypeRef? = null,
    val body: List<Stmt> = emptyList(),
    val env: Env? = null,
    val owner: ClassDef? = null,
    val native: Native? = null,
    val bound: Instance? = null,
) {
    fun bind(instance: Instance) = Func(name, params, ret, body, env, owner, native, instance)
}

internal class ClassDef(val name: String, val superclass: ClassDef?) {
    var fields: List<FieldDecl> = emptyList()
    val methods = HashMap<String, Func>()
    val statics = HashMap<String, Func>()
    val privateNames = HashSet<String>()

    private fun lineage(): Sequence<ClassDef> = generateSequence(this) { it.superclass }
    fun chain(): List<ClassDef> = lineage().toList().asReversed()
    fun findMethod(name: String): Func? = lineage().firstNotNullOfOrNull { it.methods[name] }
    fun findStatic(name: String): Func? = lineage().firstNotNullOfOrNull { it.statics[name] }
    fun isSubclass(other: ClassDef) = lineage().any { it === other }
    fun isPrivate(name: String) = lineage().any { name in it.privateNames }
}

internal class Instance(val cls: ClassDef) {
    val fields = HashMap<String, Any?>()
    val fieldTypes = HashMap<String, TypeRef>()
    val immutable = HashSet<String>()
}

internal class Module(val name: String, val members: Map<String, Any?>)

internal fun typeName(v: Any?): String = when (v) {
    null -> "Null"
    is Boolean -> "Bool"
    is Long -> "Int"
    is Double -> "Float"
    is String -> "String"
    is List<*> -> "Array"
    is CDict -> "Dict"
    is Func -> "Function"
    is Instance -> v.cls.name
    is ClassDef -> "Class<${v.name}>"
    is Module -> v.name
    else -> "Native"
}

internal fun truthy(v: Any?): Boolean = when (v) {
    null -> false
    is Boolean -> v
    is Long -> v != 0L
    is Double -> v != 0.0
    is String -> v.isNotEmpty()
    else -> true
}

internal fun isNumber(v: Any?) = v is Long || v is Double
internal fun num(v: Any?): Double = (v as Number).toDouble()

internal fun equal(a: Any?, b: Any?, depth: Int = 0): Boolean {
    if (isNumber(a) && isNumber(b)) return if (a is Long && b is Long) a == b else num(a) == num(b)
    if (a is String && b is String) return nfc(a) == nfc(b)
    if (a is Boolean && b is Boolean) return a == b
    if (a is List<*> && b is List<*>) {
        if (a === b) return true
        if (depth > 100) throw StackOverflowError() // arrays que se contienen a sí mismos
        return a.size == b.size && a.indices.all { equal(a[it], b[it], depth + 1) }
    }
    return a === b
}

/** Decimal más corto que reproduce el valor, con el mismo formato que la implementación Python. */
internal fun formatDouble(d: Double): String {
    if (d.isNaN()) return "nan"
    if (d.isInfinite()) return if (d < 0) "-inf" else "inf"
    if (d == 0.0) return if (1.0 / d < 0) "-0.0" else "0.0"
    val exact = BigDecimal(d)
    var shortest = exact
    for (precision in 1..17) {
        shortest = exact.round(MathContext(precision))
        if (shortest.toDouble() == d) break
    }
    shortest = shortest.stripTrailingZeros()
    val digits = shortest.unscaledValue().abs().toString()
    val exponent = digits.length - 1 - shortest.scale()
    val sign = if (d < 0) "-" else ""
    if (exponent < -4 || exponent >= 16) {
        val mantissa = if (digits.length == 1) digits else digits[0] + "." + digits.substring(1)
        return "$sign$mantissa" + "e" + (if (exponent < 0) "-" else "+") + Math.abs(exponent).toString().padStart(2, '0')
    }
    val plain = shortest.abs().toPlainString()
    return sign + if ('.' in plain) plain else "$plain.0"
}

/** Representación textual (§4.3). Devuelve null si supera `limit` caracteres. */
internal fun display(v: Any?, limit: Int = 10_000_000): String? {
    val out = StringBuilder()
    var budget = limit
    fun go(value: Any?, quoted: Boolean, depth: Int): Boolean {
        if (value is List<*> || value is CDict) {
            if (depth > 100) throw StackOverflowError()
            if (value is List<*>) {
                out.append('[')
                value.forEachIndexed { i, x ->
                    if (i > 0) out.append(", ")
                    if (!go(x, true, depth + 1)) return false
                }
                out.append(']')
            } else {
                out.append('{')
                (value as CDict).data.values.forEachIndexed { i, (k, x) ->
                    if (i > 0) out.append(", ")
                    if (!go(k, true, depth + 1)) return false
                    out.append(": ")
                    if (!go(x, true, depth + 1)) return false
                }
                out.append('}')
            }
            return out.length <= limit
        }
        val text = when (value) {
            null -> "null"
            is Boolean, is Long -> value.toString()
            is Double -> formatDouble(value)
            is String -> if (quoted) "\"$value\"" else value
            is Func -> "<func ${value.name}>"
            is Instance -> "<${value.cls.name}>"
            is ClassDef -> "<class ${value.name}>"
            else -> "<${typeName(value)}>"
        }
        budget -= text.length + 2
        if (budget < 0) return false
        out.append(text)
        return true
    }
    return if (go(v, false, 0)) out.toString() else null
}

private fun extends(cp: Int): Boolean {
    if (cp < 0x300) return false
    val type = Character.getType(cp)
    return type == Character.NON_SPACING_MARK.toInt() || type == Character.COMBINING_SPACING_MARK.toInt() ||
        type == Character.ENCLOSING_MARK.toInt() || cp == 0x200C || cp == 0x200D || cp in 0xFE00..0xFE0F ||
        cp in 0x1F3FB..0x1F3FF || cp in 0xE0020..0xE007F
}

private fun regional(cp: Int) = cp in 0x1F1E6..0x1F1FF

/** Caracteres percibidos: mismas reglas que `cyn/graphemes.py`. */
internal fun graphemes(s: String): List<String> {
    if (s.all { it.code < 0x80 && it != '\r' }) return s.map { it.toString() }
    val out = ArrayList<StringBuilder>()
    var i = 0
    while (i < s.length) {
        val cp = s.codePointAt(i)
        i += Character.charCount(cp)
        val last = out.lastOrNull()
        if (last != null) {
            val tail = last.codePointBefore(last.length)
            val joins = extends(cp) || (tail == 0x200D && cp > 0x2000) || (cp == 10 && last.toString() == "\r") ||
                (regional(cp) && last.codePointCount(0, last.length) == 1 && regional(tail))
            if (joins) { last.appendCodePoint(cp); continue }
        }
        out.add(StringBuilder().appendCodePoint(cp))
    }
    return out.map { it.toString() }
}

/** Orden por punto de código (no por unidades UTF-16), igual que Python. */
internal fun compareText(a: String, b: String): Int {
    var i = 0
    while (i < a.length && i < b.length) {
        val x = a.codePointAt(i)
        val y = b.codePointAt(i)
        if (x != y) return x.compareTo(y)
        i += Character.charCount(x)
    }
    return a.length.compareTo(b.length)
}
