# CYN — el lenguaje de scripting de Cynaxia Engine

**CYN** (`.cyn`) es un lenguaje de scripting pequeño, de tipado opcional y orientado a objetos, diseñado para escribir la lógica de videojuegos 2D. Es el lenguaje de [Cynaxia Engine](https://github.com/mismelpoulout/cynaxia-engine), un motor 2D para macOS e iOS (Swift + Metal) con editor propio. Este repositorio contiene la **especificación del lenguaje**, una **suite de conformidad** que cualquier implementación puede usar, la **implementación de referencia en Swift** y la **extensión de VS Code**.

> **CYN es un lenguaje, no una librería de Swift.** Su comportamiento lo define la [especificación](docs/especificacion.md); Swift es solo la implementación de referencia. Cualquiera puede implementar CYN para Android, Windows, Linux, la web u otro lenguaje y comprobar que lo hace bien con la [suite de conformidad](conformance/README.md). Mira [Implementar CYN en otra plataforma](docs/implementar-cyn.md).

```cyn
class Player extends Character2D {
    var speed: Float = 190.0
    var jumpForce: Float = 420.0

    func onUpdate(delta: Float) {
        velocity.x = Input.axis("left", "right") * speed
        if Input.pressed("jump") && isGrounded {
            velocity.y = -jumpForce
            Audio.play("jump")
        }
        moveAndSlide(delta)
    }
}
```

Un script es una clase. El motor llama a `onReady`, `onUpdate`, `onTriggerEnter`… y tú escribes qué hace cada entidad.

## Por qué CYN

- **Fácil de leer**: sintaxis cercana a Swift/JavaScript, llaves, sin punto y coma obligatorio.
- **Seguro**: comprobador estático (nombres, tipos, constantes) que avisa **antes** de ejecutar, y límites que impiden que un bucle infinito congele el juego.
- **Tipado opcional**: empieza sin tipos y añádelos (`Int`, `Float`, `String?`…) donde quieras que el lenguaje los vigile.
- **Embebible**: sin dependencias, ni motor, ni UI. Cualquier app Swift puede ejecutarlo y exponerle sus propias funciones.
- **Con herramientas**: CLI (`cyn`), editor visual, y extensión de VS Code con errores en vivo y autocompletado.

## Documentación

| Documento | Qué encontrarás |
|---|---|
| [Video tutorial inicial](docs/video-tutorial.md) | 7 minutos: qué es CYN, cómo surgió, para qué sirve, cómo funciona y su licencia. |
| [Especificación del lenguaje](docs/especificacion.md) | Definición formal: léxico, gramática, semántica, errores, interfaz con el anfitrión. |
| [Implementar CYN en otra plataforma](docs/implementar-cyn.md) | Cómo crear una implementación para Android, Windows, Linux, web u otro lenguaje. |
| [Tutorial: tu primer juego](docs/tutorial-primer-juego.md) | De cero a un plataformas con un peligro nuevo, paso a paso. **Empieza aquí.** |
| [Guía del lenguaje](docs/guia-del-lenguaje.md) | Variables, tipos, operadores, funciones, clases, errores, eventos. |
| [Biblioteca estándar](docs/biblioteca-estandar.md) | Funciones globales, `Math`, arrays, diccionarios, texto, `Events`. |
| [API del motor](docs/api-del-motor.md) | `Input`, `Scene`, `Physics`, `Camera`, `Audio`, `Save`… y los miembros de las entidades. |
| [Códigos de error](docs/errores.md) | Qué significa cada `E…`, `P…`, `S…`, `R…`, `L…`, `V…` y cómo arreglarlo. |
| [Herramientas](docs/herramientas.md) | `cyn`, el editor, la extensión de VS Code y cómo usar CYN desde Swift. |

## Empezar en 2 minutos

1. **Compila la herramienta `cyn`** (necesitas Xcode / Swift 5.9+ en macOS 13+):

   ```sh
   git clone https://github.com/mismelpoulout/cynaxia-engine.git
   cd cynaxia-engine
   swift build -c release --product cyn
   ```

2. **Ejecuta un script**: crea `hola.cyn`

   ```cyn
   let nombre = "mundo"
   print("Hola, " + nombre)
   ```

   ```sh
   .build/release/cyn run hola.cyn      # → Hola, mundo
   ```

3. **Crea un juego**:

   ```sh
   .build/release/cyn project create MiJuego --template platformer
   ```

   y sigue el [tutorial](docs/tutorial-primer-juego.md).

4. **Instala la extensión de VS Code** para tener errores en vivo y autocompletado:

   ```sh
   code --install-extension vscode-cyn/cyn-language-0.2.1.vsix
   ```

## Usar el lenguaje desde Swift

```swift
// Package.swift
.package(url: "https://github.com/mismelpoulout/cynaxia-language.git", branch: "main")
```

```swift
import CYNLanguage

let problemas = CYN.check(source: "let a = 1\na = 2", file: "demo.cyn")
problemas.forEach { print($0.text) }     // demo.cyn:2:1: error[S002]: No se puede reasignar la constante 'a'

try CYN.run(source: #"print("hola")"#) { print("salida:", $0) }
```

Incluye lexer, parser, comprobador de tipos (`Checker`), formateador, intérprete y biblioteca estándar. Más en [herramientas](docs/herramientas.md#usar-el-lenguaje-como-librería-swift).

## Estructura del repositorio

| Ruta | Contenido |
|---|---|
| `Sources/CYNLanguage` | **Implementación de referencia (Swift)**: lexer, parser, `Checker`, `Formatter`, intérprete y biblioteca estándar. |
| `python/` | Intérprete para **Python** (`cyn-runtime`). |
| `kotlin/` | Intérprete para **Kotlin y Android** (`runtime-android`). |
| `conformance/` | **Suite de conformidad** independiente de Swift (programas con su salida esperada y casos de anfitrión) y su `run.sh`. |
| `Tests/CYNLanguageTests` | Pruebas de la implementación de referencia, incluida la suite de conformidad (`swift test`). |
| `vscode-cyn/` | Extensión de VS Code (gramática, snippets, diagnósticos, autocompletado) y su `.vsix`. |
| `docs/` | Documentación. `api-del-motor.md` se genera con `node tools/gen-engine-api.js` desde `vscode-cyn/data/api.json`. |
| `tools/` | Utilidades de mantenimiento. |

## Usar el lenguaje desde Kotlin y Python

Ver [CYN en Kotlin y Python](docs/kotlin-y-python.md).

## Contribuir

```sh
swift test                         # pruebas del lenguaje + suite de conformidad
conformance/run.sh <ejecutable>    # suite de conformidad contra cualquier implementación
node vscode-cyn/test/run.js        # pruebas de la extensión
node tools/gen-engine-api.js       # regenerar la referencia de la API del motor
```

Si añades una API al motor, actualiza `vscode-cyn/data/api.json` (alimenta el autocompletado **y** la documentación) y regenera `docs/api-del-motor.md`.

## Licencia y autoría

CYN es software libre bajo la licencia [MIT](LICENSE).

Copyright © 2026 mismelpoulout.
