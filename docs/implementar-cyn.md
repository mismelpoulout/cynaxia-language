# Implementar CYN en otra plataforma o lenguaje

CYN es un **lenguaje**, no una librería de Swift. La [especificación](especificacion.md) define cómo debe comportarse y la [suite de conformidad](../conformance/README.md) lo comprueba automáticamente. Si quieres usar CYN en **Android, Windows, Linux, la web** o desde **otro lenguaje** (Kotlin, C#, Rust, C++, JavaScript, Python…), puedes escribir tu propia implementación sin depender de este código.

## Qué debes construir

Una implementación del Núcleo es un programa (o librería) que convierte texto CYN en comportamiento. La estructura de la implementación de referencia, que puedes seguir o no, es:

| Etapa | Qué hace | Referencia (Swift) | Especificación |
|---|---|---|---|
| Lexer | Convierte el texto en *tokens* | `Lexer.swift` (~100 líneas) | [§2](especificacion.md#2-estructura-léxica) |
| Parser | Construye el árbol sintáctico | `Parser.swift` + `AST.swift` (~400 líneas) | [§3](especificacion.md#3-gramática) |
| Comprobador | Errores estáticos (`S…`): nombres, constantes, tipos, ámbitos | `Checker.swift` (~200 líneas) | [§14](especificacion.md#14-diagnósticos), [errores](errores.md) |
| Intérprete | Ejecuta el árbol | `Interpreter.swift`, `Value.swift` (~700 líneas) | [§4–§12](especificacion.md#4-valores-y-tipos) |
| Biblioteca | `print`, `Math`, métodos de `Array`/`Dict`/`String`… | `StandardLibrary.swift` (~200 líneas) | [§13](especificacion.md#13-biblioteca-estándar) |

Todo el lenguaje ronda las **1 700 líneas** en la implementación de referencia. No necesitas dependencias: ni un motor gráfico, ni una VM.

## Pasos recomendados

1. **Lee la [especificación](especificacion.md)** completa, y el [tutorial](tutorial-primer-juego.md) para ver el estilo del lenguaje.
2. **Empieza por el lexer y el parser** y comprueba con la categoría `diagnostics` de la suite que detectas los errores `E…` y `P…`.
3. **Añade expresiones, sentencias y funciones** (categorías `lexical`, `expressions`, `statements`, `functions`).
4. **Añade colecciones y la biblioteca** (`collections`, `stdlib`).
5. **Añade clases y excepciones** (`classes`, `errors`).
6. **Añade el comprobador estático y los límites** (`diagnostics`, `runtime_errors`).
7. **Expón el contrato de línea de comandos** `tu-ejecutable run archivo.cyn` y pasa la suite completa:

   ```sh
   conformance/run.sh ./tu-ejecutable
   ```

8. **Diseña la interfaz con el anfitrión** ([§16](especificacion.md#16-interfaz-con-el-anfitrión)) para que tu aplicación pueda registrar módulos propios.

## Qué es el Núcleo y qué es el motor

| | Núcleo del lenguaje | Módulos de un motor de juegos |
|---|---|---|
| Ejemplos | Variables, clases, `Math`, `Events`, `print` | `Input`, `Scene`, `Audio`, `Physics`, `Camera`… |
| Dónde se define | [Especificación](especificacion.md) | [API del motor](api-del-motor.md) (Cynaxia Engine) |
| ¿Obligatorio? | Sí, para ser conforme | No: los aporta el anfitrión |

Tu implementación puede ofrecer **sus propios módulos** (por ejemplo, un `Input` para Android) sin dejar de ser conforme. Si quieres ejecutar **juegos existentes de Cynaxia Engine**, tu anfitrión debe implementar además los módulos de la [API del motor](api-del-motor.md) con el mismo comportamiento.

## Plataformas y enfoques posibles

Ya existen implementaciones para Python y para Kotlin/Android (ver la lista de abajo). El resto es orientación, no un compromiso.

| Objetivo | Enfoque |
|---|---|
| Android | Intérprete en Kotlin o C++ (NDK); o usar el Swift SDK para Android con la implementación de referencia. |
| Windows / Linux | Intérprete en C, C++, Rust o C#; o compilar la implementación de referencia con la toolchain de Swift. |
| Web | Intérprete en JavaScript/TypeScript o Rust → WebAssembly. |
| Otros lenguajes de scripting | Librería nativa con interfaz en C que cualquier lenguaje pueda cargar. |
| Sin escribir un intérprete | Ejecutar `cyn run` y `cyn check --json` como proceso externo desde cualquier lenguaje. |

## Compatibilidad entre implementaciones

- Un programa **solo del Núcleo** debe comportarse igual en todas las implementaciones conformes, salvo lo [definido por la implementación](especificacion.md#17-definido-por-la-implementación).
- Si encuentras algo que la especificación no aclara, **abre un *issue***: lo ideal es resolverlo añadiendo una regla a la especificación y una prueba a la suite.
- Si dos implementaciones difieren y la suite no lo detecta, falta una prueba.

## Lista de implementaciones

| Implementación | Lenguaje | Plataformas | Estado |
|---|---|---|---|
| **Referencia** (`Sources/CYNLanguage`) | Swift | macOS, iOS | Pasa la suite completa. Ver [herramientas](herramientas.md). |
| [`python/`](../python) | Python 3.12+ | Linux, macOS | Pasa la suite completa. Ver [CYN en Kotlin y Python](kotlin-y-python.md). |
| [`kotlin/`](../kotlin) | Kotlin | Android, JVM | Pasa la suite completa (probado en JVM de escritorio). |

¿Has hecho una implementación? Abre un *pull request* añadiéndola a esta tabla con el enlace y el resultado de `conformance/run.sh`.

## Licencia

CYN y su suite de pruebas se publican bajo la licencia [MIT](../LICENSE): puedes escribir implementaciones propias, comerciales o no, y usar la suite para verificarlas. Se agradece (no se exige) citar el origen del lenguaje: Copyright © 2026 mismelpoulout.
