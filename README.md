# CYNLanguage

**CYN** es el lenguaje de scripting de Cynaxia Engine. Este repositorio es la librería del lenguaje como **paquete Swift independiente**: no depende del motor, de Metal ni de ninguna UI.

Incluye lexer, parser, comprobador de tipos (`Checker`), formateador, intérprete y biblioteca estándar (`Math`, cadenas, arrays, diccionarios).

```swift
// Package.swift de tu proyecto
.package(url: "https://github.com/mismelpoulout/cynaxia-language.git", branch: "main")
```

```bash
swift build
swift test          # 28 tests del lenguaje
```

El motor (`CYNRuntime`) usa esta misma librería: los módulos de juego (`Input`, `Scene`, `Audio`…) se registran desde fuera con `defineGlobal`. Para colorear `.cyn` en VS Code, mira `vscode-cyn/`.


## Extensión de VS Code

`vscode-cyn/` contiene la extensión (errores en vivo, autocompletado, hover, snippets) con su `.vsix` empaquetado. Ver `vscode-cyn/README.md`.

El motor que usa este lenguaje: https://github.com/mismelpoulout/cynaxia-engine
