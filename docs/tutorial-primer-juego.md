# Tutorial: tu primer juego en CYN

En unos 20 minutos vas a crear un juego de plataformas, entender sus scripts, cambiar cómo se mueve el jugador y añadir un peligro nuevo (lava) con tu propio script. Necesitas el motor compilado y la herramienta `cyn` (ver [herramientas](herramientas.md)).

## 1. Crear el proyecto

```sh
cyn project create MiJuego --template platformer
cyn project validate MiJuego
# → OK: proyecto 'MiJuego' válido (4 escenas, 6 scripts, 0 advertencias)
```

Esto crea:

```
MiJuego/
├── project.cynproj      ← nombre, escena principal y tamaño de ventana
├── scenes/              ← title, level1, win, lose (.cynscene)
├── scripts/             ← tu código CYN
│   ├── game.cyn         (variables globales: score, lives…)
│   ├── player.cyn       (el jugador)
│   ├── enemy.cyn  items.cyn  ui.cyn  rig.cyn
├── tests/               ← pruebas que se ejecutan con `cyn test`
└── assets/              ← texturas, audio, fuentes
```

## 2. Probarlo

Abre el proyecto en el editor y pulsa **▶ Ejecutar**. Controles: flechas o `A`/`D` para moverte, `Espacio` para saltar y `Enter` para aceptar en los menús.

Sin editor puedes simular el juego sin ventana, por ejemplo 120 fotogramas del nivel 1:

```sh
cyn project run MiJuego --frames 120 --scene level1
# → scene=level1 entities=268 t=2.00s player=(0,273)
```

## 3. Leer el script del jugador

Abre `scripts/player.cyn`. Verás algo así:

```cyn
class Player extends Character2D {
    var health: Int = 100
    var speed: Float = 190.0
    var jumpForce: Float = 420.0

    func onReady() {
        health = 100
        Camera.follow(name)          // la cámara sigue a esta entidad
    }

    func onUpdate(delta: Float) {
        var direction = Input.axis("left", "right")
        velocity.x = direction * speed
        if Input.pressed("jump") && isGrounded {
            velocity.y = -jumpForce
            Audio.play("jump")
        }
        moveAndSlide(delta)          // mueve el cuerpo con colisiones y gravedad
    }
}
```

Claves:

- `class Player extends Character2D`: un script es una clase. La entidad de la escena cuyo campo *Script* es `Player` usa esta clase.
- `onReady()` se ejecuta una vez al crearse la entidad; `onUpdate(delta)` cada fotograma, con `delta` = segundos desde el anterior.
- `Input.axis("left", "right")` devuelve -1…1 (teclado, mando o joystick táctil).
- `velocity`, `isGrounded`, `moveAndSlide` vienen de `Character2D`.

## 4. Cambiar cómo se siente el juego

Edita los números del principio de la clase:

```cyn
var speed: Float = 260.0       // más rápido
var jumpForce: Float = 520.0   // salta más alto
```

Guarda (`⌘S`) y pulsa de nuevo **▶ Ejecutar**. Cambia también `lives` en `game.cyn` (`var lives = 3`) para tener más vidas.

## 5. Crear un peligro: la lava

Crea `scripts/lava.cyn`:

```cyn
// Lava: si el jugador la toca, pierde una vida y reaparece al inicio del nivel.
class Lava extends Node2D {
    var danio: Int = 1

    func onTriggerEnter(other) {
        if other.hasTag("player") {
            lives -= danio
            Camera.shake(6.0, 0.3)
            if lives <= 0 {
                Scene.change("lose")
            } else {
                Scene.reload()
            }
        }
    }
}
```

Qué hace cada pieza:

- `onTriggerEnter(other)` se llama cuando otra entidad entra en el **trigger** de esta. `other` es esa entidad.
- `other.hasTag("player")` filtra: solo nos importa el jugador.
- `lives` es una variable global definida en `game.cyn`.
- `Camera.shake(amplitud, segundos)` sacude la cámara; `Scene.reload()` reinicia el nivel; `Scene.change("lose")` va a la pantalla de derrota.

### Colocarla en el nivel

1. Abre la escena `level1` en el editor.
2. Añade una entidad nueva con **+** en la jerarquía y llámala `lava1`.
3. En el inspector: dale un **sprite** (tamaño 64×16, color rojizo), un **collider** marcado como *trigger* y, en **Script**, elige `Lava`.
4. Colócala en el suelo, en el camino del jugador, y pulsa **▶ Ejecutar**.

Para añadir etiquetas (`tags`) o más propiedades a la entidad usa el inspector también. La validación `cyn project validate MiJuego` te avisará si una entidad usa un script que no existe.

## 6. Probar tu lógica con `cyn test`

Los archivos de `tests/` son scripts normales que usan `assert`. Crea `tests/lava_test.cyn`:

```cyn
// Pruebas ejecutables con `cyn test`: cualquier assert fallido marca la prueba como fallida.
let danio = 1
var vidas = 3
vidas -= danio
assert(vidas == 2, "la lava quita una vida")
assert(max(0, vidas - 10) == 0, "las vidas no bajan de 0")
```

```sh
cyn test MiJuego
# → PASS lava_test.cyn
# → PASS logic_test.cyn
# → 2/2 pruebas correctas
```

## 7. Cuando algo falla

- Un **error de sintaxis** en un script (`P001`…) aparece en la pestaña **Problemas** con archivo y línea. Mientras exista, las entidades que usan ese script no funcionan y el motor también dirá `V002`/`L004` por cada una: arregla primero el primer error.
- Un **error en tiempo de ejecución** detiene el script y la barra del editor muestra *DETENIDO POR ERROR*; el detalle sale en la consola.
- Todos los códigos están explicados en [errores.md](errores.md). Con la extensión de [VS Code](herramientas.md#extensión-de-vs-code) verás los errores subrayados mientras escribes.

## 8. Siguientes pasos

- Aprende el lenguaje completo en la [guía](guia-del-lenguaje.md).
- Explora todo lo que el motor ofrece en la [API del motor](api-del-motor.md): `Physics.raycast`, `Lighting`, `Audio`, `Save`, `Timer`…
- Lee los scripts de la plantilla (`enemy.cyn`, `items.cyn`, `ui.cyn`) para ver patrones reales.
- Exporta tu juego como app de macOS con `cyn project export MiJuego --out builds`.
