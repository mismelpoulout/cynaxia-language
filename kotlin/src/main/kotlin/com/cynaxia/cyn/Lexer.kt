package com.cynaxia.cyn

internal enum class T { IDENT, INT, FLOAT, STRING, KEYWORD, OP, EOF }

internal class Token(val kind: T, val value: Any?, val line: Int, val column: Int, val newlineBefore: Boolean)

private val KEYWORDS = ("import class extends func var let const if else while for in return break continue true false " +
    "null try catch throw finally new self super emit on private static and or not as").split(" ").toHashSet()
private val TWO = "== != <= >= && || += -= *= /= %= -> .. ??".split(" ").toHashSet()
private const val ONE = "+-*/%=<>!(){}[],.:;?"
private val ESCAPES = mapOf('n' to '\n', 't' to '\t', 'r' to '\r', '0' to '\u0000', '"' to '"', '\\' to '\\')

private fun alpha(c: Char) = c in 'a'..'z' || c in 'A'..'Z' || c == '_' || c.code >= 0x80
private fun digit(c: Char) = c in '0'..'9'

internal fun tokenize(src: String, file: String): List<Token> {
    val out = ArrayList<Token>()
    var i = 0
    var line = 1
    var col = 1
    var newline = false
    val n = src.length
    fun peek(o: Int = 0) = if (i + o < n) src[i + o] else '\u0000'
    fun advance() {
        if (src[i] == '\n') { line++; col = 1 } else col++
        i++
    }
    while (true) {
        while (i < n) {
            val c = src[i]
            if (c == '\n') { newline = true; advance() }
            else if (c == ' ' || c == '\t' || c == '\r') advance()
            else if (c == '#' || (c == '/' && peek(1) == '/')) { while (i < n && src[i] != '\n') advance() }
            else if (c == '/' && peek(1) == '*') {
                val l = line
                val cc = col
                advance(); advance()
                while (i < n && !(src[i] == '*' && peek(1) == '/')) advance()
                if (i >= n) throw CynError("E001", "Comentario de bloque sin cerrar", file, l, cc)
                advance(); advance()
            } else break
        }
        val atLine = line
        val atCol = col
        fun push(kind: T, value: Any?) {
            out.add(Token(kind, value, atLine, atCol, newline))
            newline = false
        }
        if (i >= n) {
            out.add(Token(T.EOF, null, atLine, atCol, true))
            return out
        }
        val c = src[i]
        if (alpha(c)) {
            val s = i
            while (i < n && (alpha(src[i]) || digit(src[i]))) advance()
            val word = src.substring(s, i)
            push(if (word in KEYWORDS) T.KEYWORD else T.IDENT, word)
        } else if (digit(c)) {
            val s = i
            var isFloat = false
            while (i < n && (digit(src[i]) || src[i] == '_')) advance()
            if (peek() == '.' && digit(peek(1))) {
                isFloat = true
                advance()
                while (i < n && digit(src[i])) advance()
            }
            if ((peek() == 'e' || peek() == 'E') && (digit(peek(1)) || ((peek(1) == '+' || peek(1) == '-') && digit(peek(2))))) {
                isFloat = true
                advance()
                if (peek() == '+' || peek() == '-') advance()
                while (i < n && digit(src[i])) advance()
            }
            val text = src.substring(s, i).replace("_", "")
            if (isFloat) push(T.FLOAT, text.toDouble())
            else push(T.INT, text.toLongOrNull()
                ?: throw CynError("E002", "Entero fuera de rango: ${text.take(40)}", file, atLine, atCol))
        } else if (c == '"') {
            advance()
            val chars = StringBuilder()
            while (true) {
                if (i >= n || src[i] == '\n') throw CynError("E003", "String sin cerrar", file, atLine, atCol)
                val d = src[i]
                if (d == '"') { advance(); break }
                if (d == '\\') {
                    advance()
                    if (i >= n) throw CynError("E003", "String sin cerrar", file, atLine, atCol)
                    chars.append(ESCAPES[src[i]] ?: throw CynError("E004", "Escape inválido: \\${src[i]}", file, line, col))
                    advance()
                } else { chars.append(d); advance() }
            }
            push(T.STRING, chars.toString())
        } else {
            val three = src.substring(i, minOf(i + 3, n))
            val two = src.substring(i, minOf(i + 2, n))
            val op = when {
                three == "..." -> three
                two in TWO -> two
                c in ONE -> c.toString()
                else -> throw CynError("E005", "Carácter inesperado '$c'", file, atLine, atCol)
            }
            repeat(op.length) { advance() }
            push(T.OP, op)
        }
    }
}
