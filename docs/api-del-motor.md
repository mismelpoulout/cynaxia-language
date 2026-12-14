# API del motor (Cynaxia Engine)

> Este archivo se genera con `node tools/gen-engine-api.js` a partir de `vscode-cyn/data/api.json`. No lo edites a mano: edita el JSON y vuelve a generarlo.

Estos módulos y funciones **los añade el motor** al lenguaje; no existen al ejecutar CYN fuera de un juego. Para lo que trae el lenguaje en sí, consulta la [biblioteca estándar](biblioteca-estandar.md).

## Eventos de una entidad

Un script es una clase que extiende `Node2D` (o `Character2D` si tiene cuerpo físico). El motor llama a estos métodos si existen:

| Método | Cuándo se llama |
|---|---|
| `func onReady()` | Se llama una vez al crear la entidad. |
| `func onUpdate(delta: Float)` | Se llama cada frame con los segundos transcurridos. |
| `func onTriggerEnter(other)` | Otra entidad entra en el trigger de esta entidad (si el collider de esta es trigger). |
| `func onCollisionEnter(other)` | Esta entidad choca con otra (si su collider no es trigger). |

## Funciones globales

| Firma | Descripción |
|---|---|
| `print(...valores)` | Escribe en la consola del editor. |
| `str(valor) -> String` | Convierte a texto. |
| `int(valor) -> Int` | Convierte a entero. |
| `float(valor) -> Float` | Convierte a decimal. |
| `type(valor) -> String` | Nombre del tipo del valor. |
| `len(valor) -> Int` | Longitud de texto, array o diccionario. |
| `abs(x) -> Int \| Float` | Valor absoluto (conserva Int si recibe Int). |
| `floor(x) -> Int` | Redondea hacia abajo. |
| `ceil(x) -> Int` | Redondea hacia arriba. |
| `round(x) -> Int` | Redondea al más cercano. |
| `sqrt(x) -> Float` | Raíz cuadrada. |
| `max(a, b, ...) -> número` | El mayor de dos o más números. |
| `min(a, b, ...) -> número` | El menor de dos o más números. |
| `clamp(x, minimo, maximo) -> número` | Limita x al rango. |
| `instanceOf(objeto, Clase) -> Bool` | ¿El objeto es de esa clase? |
| `assert(condicion, mensaje?)` | Falla (y detiene el test) si la condición es falsa. |

## Módulos

### Input

Entrada del jugador (teclado, mando y pantalla táctil comparten acciones: left, right, up, down, jump, run, crouch, grab, interact, pause).

| Firma | Descripción |
|---|---|
| `pressed(accion: String) -> Bool` | true sólo en el frame en que se pulsa la acción. |
| `down(accion: String) -> Bool` | true mientras la acción está mantenida. |
| `axis(negativa: String, positiva: String) -> Float` | Eje -1…1. Con stick analógico o joystick táctil devuelve el valor continuo. |
| `bind(accion: String, tecla1: String, ...)` | Reasigna las teclas de una acción (no afecta a mando ni táctil). |
| `keys(accion: String) -> Array` | Teclas asignadas a una acción. |
| `captureKey() -> String` | Tecla pulsada en este frame ("" si ninguna). Para pantallas de reasignación. |
| `device() -> String` | Último dispositivo usado: "keyboard", "gamepad" o "touch". |
| `glyph(accion: String) -> String` | Etiqueta del control de esa acción en el dispositivo activo ("E", "CUADRADO", "X", "ACCION"…). Úsala en los avisos al jugador. |
| `touchLayout(disposicion: String)` | Controles en pantalla táctil: "full" (joystick + botones), "story" (tocar = avanzar + botón saltar) o "none". |
| `setContext(etiqueta: String, accion: String = "interact")` | Qué muestra y hace el botón contextual táctil ("HABLAR", "AGARRAR"…). Etiqueta vacía = nada que hacer. Acción: "interact" o "grab". |
| `stickX() -> Float` | Stick/joystick horizontal, -1…1. |
| `stickY() -> Float` | Stick/joystick vertical, -1…1 (abajo es positivo). |

### Time

Tiempo del juego.

| Firma | Descripción |
|---|---|
| `delta: Float` | Segundos del último frame. |
| `elapsed: Float` | Segundos desde que arrancó la escena. |

### Scene

Escena activa: búsqueda, creación y cambio de entidades y escenas.

| Firma | Descripción |
|---|---|
| `find(nombre: String) -> Node2D \| null` | Entidad por nombre (null si no existe). |
| `findByTag(etiqueta: String) -> Array` | Todas las entidades con esa etiqueta. |
| `change(escena: String)` | Cambia de escena al final del frame. |
| `reload()` | Recarga la escena actual. |
| `spawn({name, x, y, w, h, color, texture, layer, solid, trigger, body, tags, script}) -> Node2D` | Crea una entidad en tiempo de ejecución a partir de un diccionario. |
| `name: String` | Nombre de la escena actual. |
| `gravity: Float` | Gravedad vertical del mundo. |

### Physics

Consultas físicas.

| Firma | Descripción |
|---|---|
| `raycast(x0, y0, x1, y1, mask = 65535, ignorar = "", triggers = false) -> Dict \| null` | Rayo entre dos puntos. Devuelve {x, y, distance, nx, ny, entity} o null. |
| `overlapCircle(x, y, radio, mask = 65535) -> Array` | Entidades que tocan un círculo. |

### Lighting

Iluminación de la escena.

| Firma | Descripción |
|---|---|
| `level(x: Float, y: Float) -> Float` | Iluminación en un punto del mundo (0 oscuridad, 1 luz total); misma regla que el render. |
| `enabled: Bool` | Activa o desactiva la iluminación. |
| `ambient: Float` | Luz ambiente 0…1. |

### Camera

Cámara 2D.

| Firma | Descripción |
|---|---|
| `follow(nombre: String)` | Sigue a una entidad. |
| `stopFollow()` | Deja de seguir. |
| `setLimits(x0, y0, x1, y1)` | Límites del mundo para la cámara. |
| `clearLimits()` | Quita los límites. |
| `lookAhead(dx, dy)` | Desplaza la cámara hacia donde mira el jugador. |
| `shake(amplitud: Float, segundos: Float)` | Sacudida decreciente (se escala con el ajuste cameraShake). |
| `position: Vec2` | Posición de la cámara. |
| `zoom: Float` | Zoom de la cámara (1 = normal). |

### Audio

Sonido y música por buses (sfx, ambient, master).

| Firma | Descripción |
|---|---|
| `play(nombre: String, volumen = 1, bucle = false, bus = "sfx")` | Reproduce un sonido. El volumen final es volumen × bus × master. |
| `stop(nombre: String)` | Detiene un sonido. |
| `stopAll()` | Detiene todos los sonidos. |
| `setVolume(bus: String, valor: Float)` | Volumen del bus 0…1 (se guarda en Settings). |
| `volume(bus: String) -> Float` | Volumen actual del bus. |

### Window

Ventana del juego.

| Firma | Descripción |
|---|---|
| `available: Bool` | true si hay una ventana anfitriona. |
| `fullscreen: Bool` | Pantalla completa (se guarda en Settings). |
| `width: Int` | Ancho del contenido. |
| `height: Int` | Alto del contenido. |
| `brightness: Float` | Brillo de pantalla (1 = sin cambio, 0.5…2). |
| `setSize(ancho, alto)` | Cambia el tamaño (se ignora en pantalla completa). |

### Timer

Temporizadores.

| Firma | Descripción |
|---|---|
| `after(segundos: Float, funcion) -> Int` | Ejecuta la función una vez. Devuelve un id. |
| `every(segundos: Float, funcion) -> Int` | Ejecuta la función cada intervalo. Devuelve un id. |
| `cancel(id: Int)` | Cancela un temporizador. |

### Save

Partida guardada (save.json).

| Firma | Descripción |
|---|---|
| `set(clave: String, valor)` | Guarda un valor. |
| `get(clave: String, defecto = null)` | Lee un valor. |
| `has(clave: String) -> Bool` | ¿Existe la clave? |
| `remove(clave: String)` | Borra la clave. |
| `flush()` | Escribe a disco ahora. |

### Settings

Preferencias del jugador (settings.json): volumen, brillo, controles, ventana.

| Firma | Descripción |
|---|---|
| `set(clave: String, valor)` | Guarda un ajuste. |
| `get(clave: String, defecto = null)` | Lee un ajuste. |
| `has(clave: String) -> Bool` | ¿Existe el ajuste? |
| `remove(clave: String)` | Borra el ajuste. |

### Math

Funciones matemáticas.

| Firma | Descripción |
|---|---|
| `pi: Float` | π. |
| `sin(x: Float) -> Float` | Seno (radianes). |
| `cos(x: Float) -> Float` | Coseno (radianes). |
| `tan(x: Float) -> Float` | Tangente (radianes). |
| `atan2(y: Float, x: Float) -> Float` | Ángulo del vector (x, y). |
| `pow(base: Float, exp: Float) -> Float` | Potencia. |
| `sqrt(x: Float) -> Float` | Raíz cuadrada. |
| `lerp(a: Float, b: Float, t: Float) -> Float` | Interpolación lineal. |
| `random() -> Float` | Número aleatorio 0…1. |
| `randomInt(min: Int, max: Int) -> Int` | Entero aleatorio en [min, max]. |

### Events

Bus de eventos entre scripts.

| Firma | Descripción |
|---|---|
| `on(evento: String, funcion)` | Escucha un evento. |
| `emit(evento: String, ...args)` | Lanza un evento con argumentos. |
| `clear()` | Quita todos los oyentes. |

## Miembros de una entidad (`self`, `Scene.find(...)`, `other` en colisiones)

| Firma | Descripción |
|---|---|
| `name: String` | Nombre de la entidad. [solo lectura] |
| `position: Vec2` | Posición en el mundo. |
| `localPosition: Vec2` | Posición relativa al padre (asigna x e y). |
| `scale: Vec2` | Escala local (asigna x e y). |
| `rotation: Float` | Rotación local en radianes. |
| `visible: Bool` | Muestra u oculta el sprite. |
| `text: String` | Texto del componente de texto. |
| `frame: Int` | Fotograma actual del sprite. |
| `active: Bool` | Activa o desactiva la entidad. |
| `colliderWidth: Float` | Ancho del colisionador rectangular. |
| `colliderHeight: Float` | Alto del colisionador rectangular. |
| `colliderOffsetY: Float` | Desplazamiento vertical del colisionador. |
| `collisionLayer: Int` | Capa de colisión. |
| `emitting: Bool` | Activa la emisión de partículas. |
| `lightOn: Bool` | Enciende o apaga la luz. |
| `lightIntensity: Float` | Intensidad de la luz (≥ 0). |
| `lightRadius: Float` | Radio de la luz (≥ 1). |
| `lightDirection: Float` | Dirección del foco en radianes. |
| `velocity: Vec2` | Velocidad del cuerpo físico. (solo Character2D) |
| `isGrounded: Bool` | true si el cuerpo toca el suelo. (solo Character2D) [solo lectura] |
| `gravityScale: Float` | Multiplicador de gravedad. (solo Character2D) |
| `destroy()` | Destruye la entidad. |
| `hasTag(tag: String) -> Bool` | Indica si tiene la etiqueta. |
| `addTag(tag: String)` | Añade una etiqueta. |
| `playAnimation(name: String)` | Reproduce un clip de animación. |
| `overlapping() -> Array` | Entidades que se solapan con esta. |
| `probe(dx: Float, dy: Float) -> Array` | Entidades que tocaría desplazada (dx, dy), sin moverla. |
| `clone() -> entity` | Crea una copia de la entidad. |
| `setColor(r, g, b)` | Tiñe el sprite. |
| `setSize(w, h)` | Cambia el tamaño del sprite. |
| `burst(n: Int)` | Emite n partículas de golpe. |
| `setLightColor(r, g, b)` | Cambia el color de la luz. |
| `moveAndSlide(dt: Float)` | Mueve el cuerpo físico resolviendo colisiones. (solo Character2D) |

## Tipos del motor

- `Node2D`
- `Character2D`
- `Vec2`
