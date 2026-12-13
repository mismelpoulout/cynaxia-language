# CYN — Cynaxia Engine

Soporte para **CYN** (`.cyn`), el lenguaje de scripting de [Cynaxia Engine](https://github.com/mismelpoulout/cynaxia-engine).

## Qué incluye

| Función | Cómo se usa |
|---|---|
| **Errores en vivo** | Subrayados rojos/amarillos mientras escribes (sintaxis, tipos, referencias a otros scripts del proyecto). |
| **Autocompletado** | `Input.`, `Audio.`, `self.`… además de palabras clave, tipos, eventos y tus propias clases/funciones. `Ctrl+Espacio` para forzarlo. |
| **Ayuda de parámetros** | Al escribir `(` y `,` se muestra la firma de la función. |
| **Documentación al pasar el ratón** | Sobre cualquier función, módulo o palabra clave. |
| **Ir a definición / símbolos** | `F12` y `Ctrl+Shift+O`. |
| **Resaltado y snippets** | `class`, `onReady`, `onUpdate`, `if`, `for`… |

## Documentación

Guía completa del lenguaje, biblioteca estándar, API del motor, códigos de error y un tutorial de primer juego en el repositorio:

- [Tutorial: tu primer juego](https://github.com/mismelpoulout/cynaxia-language/blob/main/docs/tutorial-primer-juego.md)
- [Guía del lenguaje](https://github.com/mismelpoulout/cynaxia-language/blob/main/docs/guia-del-lenguaje.md)
- [Biblioteca estándar](https://github.com/mismelpoulout/cynaxia-language/blob/main/docs/biblioteca-estandar.md)
- [API del motor](https://github.com/mismelpoulout/cynaxia-language/blob/main/docs/api-del-motor.md)
- [Especificación del lenguaje](https://github.com/mismelpoulout/cynaxia-language/blob/main/docs/especificacion.md) y [cómo implementar CYN en otra plataforma](https://github.com/mismelpoulout/cynaxia-language/blob/main/docs/implementar-cyn.md)
- [Códigos de error](https://github.com/mismelpoulout/cynaxia-language/blob/main/docs/errores.md)

## Primeros pasos

1. Abre cualquier archivo `.cyn`.
2. Escribe `Input.` y verás los métodos disponibles.
3. Paleta de comandos (`Cmd/Ctrl+Shift+P`) → **CYN: Guía de inicio**.

```cyn
class Player {
    var speed = 120

    func onReady() {
        print("Hola, mundo")
    }

    func onUpdate(dt) {
        if Input.pressed("jump") { self.jump() }
    }
}
```

## Activar los errores del motor

Los errores completos los calcula la herramienta `cyn` del motor. Compílala una vez:

```sh
git clone https://github.com/mismelpoulout/cynaxia-engine.git
cd cynaxia-engine
swift build -c release --product cyn
cp .build/release/cyn /usr/local/bin/
```

La extensión busca `cyn` en `.build/release` del proyecto, `/usr/local/bin`, `/opt/homebrew/bin`, `~/.local/bin` y el `PATH`. Si está en otro sitio, usa **CYN: Indicar ruta de la herramienta cyn** o el ajuste `cyn.cliPath`.

Sin `cyn` la barra de estado mostrará **CYN básico**: sólo se comprueban llaves y cadenas sin cerrar.

## Comandos

- **CYN: Abrir documentación** · **CYN: Guía de inicio**
- **CYN: Comprobar archivo actual**
- **CYN: Indicar ruta de la herramienta cyn**

## Ajustes

| Ajuste | Por defecto | Descripción |
|---|---|---|
| `cyn.cliPath` | `""` | Ruta a `cyn` (vacío = autodetectar). |
| `cyn.diagnostics.enable` | `true` | Activa los errores en vivo. |
| `cyn.diagnostics.delay` | `400` | Milisegundos de espera tras teclear. |

## Licencia

MIT
