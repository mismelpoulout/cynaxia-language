# Suite de conformidad de CYN

Pruebas **independientes de cualquier implementación** que comprueban que un intérprete o compilador de CYN se comporta como dice la [especificación](../docs/especificacion.md). Cualquier implementación (Swift, Rust, C, Kotlin, JavaScript…) puede usarla.

```sh
conformance/run.sh <ejecutable> [filtro]
conformance/run.sh .build/release/cyn            # la implementación de referencia
conformance/run.sh ./mi-cyn classes              # solo las pruebas cuya ruta contiene "classes"
```

Salida: `N pruebas correctas, M fallidas` y la lista de fallos con el motivo. Código de salida `0` si todo pasa.

## Contrato que debe cumplir tu implementación

Tu ejecutable debe aceptar:

```
<ejecutable> run archivo.cyn
```

y comportarse así:

| Situación | Salida estándar | Flujo de error | Código de salida |
|---|---|---|---|
| El programa termina bien | Lo que imprimió `print` (una línea por llamada) | — | `0` |
| Error detectado **antes** de ejecutar (`E…`, `P…`, `S…` con gravedad *error*) | **Vacía** | Un diagnóstico por línea | `1` |
| Error de **ejecución** (`R…`) o excepción sin capturar (`R200`) | Lo impreso **antes** del error | Un diagnóstico por línea | `1` |

Formato de cada diagnóstico (flujo de error):

```
archivo.cyn:LINEA:COLUMNA: error[CODIGO]: mensaje
```

El primer diagnóstico es el que se comprueba.

## Estructura

```
conformance/tests/<categoría>/<nombre>.cyn   ← el programa
                              <nombre>.out   ← salida estándar esperada (exacta)
                              <nombre>.err   ← error esperado: "CODIGO" o "CODIGO LINEA"
```

- Si hay `.err`, el programa debe fallar con ese código (y en esa línea, si se indica). Si además hay `.out`, es lo que debe haberse impreso antes del error. Si no hay `.out`, no debe haberse impreso nada.
- Si solo hay `.out`, el programa debe terminar con éxito y producir exactamente esa salida.
- Las líneas solo se comprueban en errores estáticos (`E`, `P`, `S`); en errores de ejecución (`R`) solo el código.

| Categoría | Qué comprueba |
|---|---|
| `lexical` | Comentarios, números, textos, identificadores. |
| `expressions` | Operadores, precedencia, igualdad, valor de verdad, formato de salida. |
| `statements` | `if`, `while`, `for`, ámbitos. |
| `functions` | Parámetros, cierres, recursión, elevación (*hoisting*), tipos. |
| `collections` | Métodos de `Array`, `Dict` y `String`. |
| `classes` | Herencia, `super`, orden de inicialización, `private`, `static`. |
| `errors` | `try`/`catch`/`finally`, `throw`, `assert`. |
| `stdlib` | `Math`, conversiones, eventos, `import`. |
| `diagnostics` | Cada error `E…`, `P…` y `S…` que debe detectarse **antes** de ejecutar. |
| `runtime_errors` | Cada error `R…` en ejecución, incluidos los límites (`R900`, `R902`). |

## Qué **no** comprueba

Lo marcado como [definido por la implementación](../docs/especificacion.md#17-definido-por-la-implementación): formato de decimales con exponente, secuencias aleatorias, ordenación de texto no ASCII, mensajes y columnas de error.

## Añadir una prueba

1. Crea `tests/<categoría>/<nombre>.cyn` con un programa **pequeño y centrado en una sola regla**.
2. Escribe a mano la salida esperada según la **especificación** (no copies lo que hace una implementación: si discrepan, uno de los dos tiene un fallo).
3. Ejecuta `swift test` (la implementación de referencia incluye esta suite) o `conformance/run.sh`.
4. Si la prueba revela un caso que la especificación no cubre, añade la regla a la especificación en el mismo cambio.

La implementación de referencia en Swift ejecuta esta misma suite en `swift test` (`Tests/CYNLanguageTests/ConformanceTests.swift`).

## Casos de anfitrión

`host/reglas.cyn` y `host/reglas.json` comprueban la API de incrustación: conversión de argumentos y resultados, errores y límites. Cada caso es `{"call", "args", "expect"}` o `{"call", "args", "error"}`. Los ejecutan las pruebas de Python y de Kotlin. La categoría `tests/interop` cubre comportamientos donde los lenguajes anfitriones difieren entre sí (división, Unicode, conversiones).
