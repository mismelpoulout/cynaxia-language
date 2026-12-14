package com.cynaxia.cyn

import com.google.gson.JsonElement
import com.google.gson.JsonParser
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

private val root = File(System.getProperty("cyn.conformance"))

class ConformanceTest {
    private fun runProgram(source: File): Pair<String, CynError?> {
        val out = StringBuilder()
        return try {
            val program = parse(source.readText(), source.path)
            val error = Checker().check(program).firstOrNull { it.severity == "error" }
            if (error == null) Interpreter(output = { out.append(it).append('\n') }).run(program)
            out.toString() to error
        } catch (e: CynError) {
            out.toString() to e
        }
    }

    @Test
    fun programs() {
        val sources = File(root, "tests").walk().filter { it.extension == "cyn" }.sorted().toList()
        assertTrue(sources.size >= 117)
        val failures = sources.filter { source ->
            val (output, error) = runProgram(source)
            val base = source.path.removeSuffix(".cyn")
            val expectedOut = File("$base.out").let { if (it.exists()) it.readText() else "" }
            val expectedErr = File("$base.err")
            val errorOk = if (expectedErr.exists()) {
                val parts = expectedErr.readText().trim().split(" ")
                error?.code == parts[0] && (parts.size < 2 || error.line == parts[1].toInt())
            } else error == null
            output != expectedOut || !errorOk
        }
        assertEquals(emptyList(), failures.map { it.name })
    }

    /** Gson conserva el orden de las claves; los enteros se leen como Long y los decimales como Double. */
    private fun plain(v: JsonElement): Any? = when {
        v.isJsonNull -> null
        v.isJsonArray -> v.asJsonArray.map { plain(it) }
        v.isJsonObject -> v.asJsonObject.entrySet().associate { it.key to plain(it.value) }
        v.asJsonPrimitive.isBoolean -> v.asBoolean
        v.asJsonPrimitive.isString -> v.asString
        v.asString.any { it == '.' || it == 'e' || it == 'E' } -> v.asDouble
        else -> v.asLong
    }

    @Test
    fun hostCases() {
        val rules = CynModule(File(root, "host/reglas.cyn").readText(), "reglas.cyn")
        val cases = JsonParser.parseString(File(root, "host/reglas.json").readText()).asJsonArray
        for ((n, element) in cases.withIndex()) {
            val case = element.asJsonObject
            val name = case["call"].asString
            val args = (plain(case["args"]) as List<*>).toTypedArray()
            if (case.has("error")) {
                val expected = plain(case["error"]).let { if (it is List<*>) it else listOf(it) }
                val error = assertFailsWith<CynError>(name) { rules.call(name, *args) }
                assertTrue(error.code in expected, "$name: ${error.code}")
            } else {
                assertEquals(plain(case["expect"]).toString(), rules.call(name, *args).toString(), "$name $n")
            }
        }
    }

    @Test
    fun hostileSourcesGiveDiagnostics() {
        for (source in listOf("(".repeat(5000), "[".repeat(5000), "1" + "+1".repeat(100_000), "9".repeat(10_000))) {
            assertFailsWith<CynError> { parse(source) }
        }
    }

    @Test
    fun integrityIsEnforced() {
        assertFailsWith<CynError> { CynModule("func f() {}", expectedSha256 = "0".repeat(64)) }
    }
}
