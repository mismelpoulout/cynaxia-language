package com.cynaxia.cyn

import java.security.MessageDigest

private const val MAX_DEPTH = 32

/** Presupuesto por defecto para reglas de negocio (igual que en Python). */
val POLICY_LIMITS = Limits(maxSteps = 200_000, maxCallDepth = 64, maxSeconds = 0.25, maxArray = 10_000, maxString = 200_000)

internal fun toCyn(value: Any?, depth: Int = 0): Any? {
    require(depth <= MAX_DEPTH) { "Valor demasiado anidado para CYN" }
    return when (value) {
        null, is Boolean, is Long, is Double, is String -> value
        is Int, is Short, is Byte -> (value as Number).toLong()
        is Float -> value.toDouble()
        is List<*> -> value.mapTo(ArrayList<Any?>()) { toCyn(it, depth + 1) }
        is Map<*, *> -> CDict().also { d ->
            for ((k, v) in value) {
                val key = requireNotNull(toCyn(k, depth + 1)) { "Las claves no pueden ser null" }
                require(key is String || key is Long || key is Boolean) { "Las claves deben ser String, Int o Bool" }
                d.set(key, toCyn(v, depth + 1))
            }
        }
        else -> throw IllegalArgumentException("Tipo no permitido en CYN: ${value.javaClass.simpleName}")
    }
}

internal fun fromCyn(value: Any?, depth: Int = 0): Any? {
    require(depth <= MAX_DEPTH) { "Valor demasiado anidado" }
    return when (value) {
        null, is Boolean, is Long, is Double, is String -> value
        is List<*> -> value.map { fromCyn(it, depth + 1) }
        is CDict -> LinkedHashMap<Any, Any?>().also { m -> value.data.values.forEach { (k, v) -> m[k] = fromCyn(v, depth + 1) } }
        else -> throw IllegalArgumentException("El resultado no es un dato serializable")
    }
}

/**
 * Módulo `.cyn` analizado y comprobado. Cada llamada usa un intérprete nuevo, así que es seguro
 * entre hilos. En Android, invócalo desde `Dispatchers.Default` si la regla puede tardar.
 */
class CynModule(
    source: String,
    val name: String = "<input>",
    private val natives: Map<String, (List<Any?>) -> Any?> = emptyMap(),
    private val limits: Limits = POLICY_LIMITS,
    expectedSha256: String? = null,
) {
    val sha256: String = MessageDigest.getInstance("SHA-256").digest(source.toByteArray()).joinToString("") { "%02x".format(it) }
    private val program: Program

    init {
        if (expectedSha256 != null && expectedSha256 != sha256) throw CynError("R060", "La integridad del módulo no coincide", name)
        program = parse(source, name)
        Checker(natives.keys).check(program).firstOrNull { it.severity == "error" }?.let { throw it }
    }

    fun call(function: String, vararg args: Any?): Any? {
        val interpreter = Interpreter(output = {}, limits = limits)
        for ((nativeName, fn) in natives) {
            interpreter.defineNative(nativeName) { i, a ->
                try {
                    toCyn(fn(a.map { fromCyn(it) }))
                } catch (e: CynError) {
                    throw e
                } catch (e: Exception) {
                    throw CynError("R100", "$nativeName: argumentos inválidos", i.file)
                }
            }
        }
        val values = args.map { toCyn(it) }
        interpreter.run(program)
        val result = interpreter.invoke(function, values)
        return try {
            fromCyn(result)
        } catch (e: IllegalArgumentException) {
            throw CynError("R030", e.message ?: "Resultado inválido", name)
        }
    }
}
