package com.cynaxia.cyn

import java.io.File
import java.io.PrintStream
import kotlin.system.exitProcess

/** `cyn-kt run archivo.cyn` — contrato de la suite de conformidad. */
fun main(args: Array<String>) {
    if (args.size != 2 || args[0] !in listOf("run", "check")) {
        System.err.println("uso: cyn-kt run|check archivo.cyn")
        exitProcess(2)
    }
    val out = PrintStream(System.out, true, "UTF-8")
    val err = PrintStream(System.err, true, "UTF-8")
    val (command, file) = args
    try {
        val program = parse(File(file).readText(), file)
        val errors = Checker().check(program).filter { it.severity == "error" }
        if (errors.isNotEmpty()) {
            errors.forEach { err.println(it) }
            exitProcess(1)
        }
        if (command == "run") Interpreter(output = out::println).run(program)
    } catch (e: CynError) {
        err.println(e)
        exitProcess(1)
    }
}
