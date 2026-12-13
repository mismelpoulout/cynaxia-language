# Herramientas

## La herramienta `cyn` (línea de comandos)

`cyn` forma parte de [Cynaxia Engine](https://github.com/mismelpoulout/cynaxia-engine). Se compila una vez:

```sh
git clone https://github.com/mismelpoulout/cynaxia-engine.git
cd cynaxia-engine
swift build -c release --product cyn
cp .build/release/cyn /usr/local/bin/      # opcional: tenerlo en el PATH
cyn --version                              # → cyn 0.1.0 (CYN language 0.1.0)
```

### Trabajar con un archivo

| Comando | Qué hace |
|---|---|
| `cyn run archivo.cyn` | Comprueba y ejecuta un script. `print` escribe en la terminal. |
| `cyn check archivo.cyn` | Análisis léxico, sintáctico y semántico **sin ejecutar**. Código de salida 1 si hay errores. |
| `cyn check archivo.cyn --json` | Lo mismo, con los diagnósticos en JSON. |
| `cyn lint archivo.cyn --stdin --json` | Como `check`, pero lee el texto por la entrada estándar y tiene en cuenta los demás scripts del proyecto. Lo usa la extensión de VS Code. |
| `cyn format archivo.cyn` | Reformatea el archivo en su sitio (`--stdout` para solo imprimirlo). |

Códigos de salida: `0` correcto · `1` errores en el código · `64` uso incorrecto · `66` archivo ilegible.

```sh
$ cyn check c.cyn
c.cyn:2:1: error[S002]: No se puede reasignar la constante 'a'
c.cyn:3:7: error[S001]: Variable no definida: 'b'
2 error(es)
```

> Fuera de un proyecto, `cyn` no conoce los módulos del motor (`Input`, `Scene`…) y `check` los marcará como no definidos. Comprueba los scripts de un juego con `cyn project validate`.

### Trabajar con un proyecto de juego

| Comando | Qué hace |
|---|---|
| `cyn project create Nombre --template empty\|platformer [--dir ruta]` | Crea un proyecto nuevo. |
| `cyn project validate [ruta]` | Valida manifiesto, escenas, scripts y referencias entre ellos. |
| `cyn project run [ruta] --frames N [--scene nombre] [--hold k1,k2]` | Ejecuta el juego **sin ventana** N fotogramas y muestra el estado final (útil para pruebas automáticas). |
| `cyn test [carpeta]` | Ejecuta todos los `tests/*.cyn` del proyecto. Un `assert` fallido marca la prueba como fallida. |
| `cyn project export [ruta] --out dir` | Empaqueta el juego como app de macOS. |
| `cyn project bench [ruta]` | Mide rendimiento (arranque, actualización, frame). |

## Editor de Cynaxia Engine

El editor (`CynaxiaEditor`) abre un proyecto, muestra la jerarquía de entidades, el inspector y los scripts, y con **▶ Ejecutar** prueba el juego dentro del editor. Los errores de scripts y de validación aparecen en la pestaña **Problemas** y el juego arranca igualmente para que puedas probar el resto. Consulta el [tutorial](tutorial-primer-juego.md).

## Extensión de VS Code

La carpeta [`vscode-cyn/`](../vscode-cyn) contiene la extensión **CYN — Cynaxia Engine**:

- Resaltado de sintaxis y *snippets* (`class`, `onUpdate`, `if`, `for`…).
- **Errores en vivo** mientras escribes (usa `cyn lint`; sin `cyn` hace una comprobación básica de llaves y cadenas).
- **Autocompletado** de módulos del motor, `self.`, eventos, palabras clave y símbolos de tu proyecto, con ayuda de parámetros y documentación al pasar el ratón.
- Ir a definición (`F12`) y esquema del archivo.

Instalación desde el `.vsix` incluido:

```sh
code --install-extension vscode-cyn/cyn-language-0.2.1.vsix
```

Más detalles y ajustes en [`vscode-cyn/README.md`](../vscode-cyn/README.md).

## Usar el lenguaje como librería Swift

La **implementación de referencia** de CYN es un paquete Swift sin dependencias (ni motor, ni Metal, ni UI). CYN no está limitado a Swift: otras implementaciones son posibles ([guía](implementar-cyn.md)).

```swift
// Package.swift
.package(url: "https://github.com/mismelpoulout/cynaxia-language.git", branch: "main")
// target
.product(name: "CYNLanguage", package: "cynaxia-language")
```

```swift
import CYNLanguage

// 1. Comprobar sin ejecutar
let problemas = CYN.check(source: "let a = 1\na = 2", file: "demo.cyn")
for p in problemas { print(p.text) }       // demo.cyn:2:1: error[S002]: No se puede reasignar la constante 'a'

// 2. Ejecutar un script y capturar su salida
try CYN.run(source: #"print("hola")"#) { linea in print("salida:", linea) }
```

Para integrarlo en tu propia aplicación:

- `CYN.check(source:file:globals:types:hostMembers:)` acepta los nombres globales, tipos y miembros que tu aplicación añade, para que el comprobador no los marque como no definidos.
- `Interpreter` expone `defineGlobal`/`defineNative` para registrar tus propias funciones y módulos, `limits` para ajustar los [límites de ejecución](guia-del-lenguaje.md#límites-de-ejecución) y `moduleLoader` para resolver `import`.
- `Parser.parse(source:file:)` devuelve el árbol sintáctico (`Program`) y `Formatter` reformatea código.

Así es exactamente como lo usa Cynaxia Engine para registrar `Input`, `Scene`, `Audio`, etc.

## Pruebas del propio lenguaje

```sh
swift test      # pruebas del lenguaje + suite de conformidad (117 programas)
```
