package com.cynaxia.cyn

/** Diagnóstico de CYN (especificación §14) con su código normativo. */
class CynError(
    val code: String,
    val detail: String,
    val file: String = "<input>",
    val line: Int = 0,
    val column: Int = 0,
    val severity: String = "error",
) : RuntimeException(detail, null, false, false) {
    override fun toString() = "$file:$line:$column: $severity[$code]: $detail"
}

/** Valor lanzado con `throw` que todavía no ha sido capturado. */
class CynThrown(val value: Any?, val line: Int = 0) : RuntimeException("throw", null, false, false)
