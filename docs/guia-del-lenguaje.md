# Guía del lenguaje CYN

CYN es un lenguaje de scripting pequeño, tipado de forma opcional y orientado a objetos. Está pensado para escribir la lógica de videojuegos 2D en [Cynaxia Engine](https://github.com/mismelpoulout/cynaxia-engine), pero el lenguaje en sí (esta guía) funciona sin el motor: lo único que cambia es qué módulos globales existen (`Input`, `Scene`, `Audio`…, ver la [API del motor](api-del-motor.md)).

La definición formal y completa está en la [especificación](especificacion.md); esta guía es la versión didáctica.

Todos los ejemplos de esta guía se han ejecutado con `cyn run`. Los comentarios `// → …` muestran lo que imprime cada línea.

## Índice

1. [Primer programa](#primer-programa)
2. [Comentarios y sintaxis básica](#comentarios-y-sintaxis-básica)
3. [Variables y constantes](#variables-y-constantes)
4. [Tipos de datos](#tipos-de-datos)
5. [Operadores](#operadores)
6. [Control de flujo](#control-de-flujo)
7. [Funciones](#funciones)
8. [Arrays, diccionarios y texto](#arrays-diccionarios-y-texto)
9. [Clases y herencia](#clases-y-herencia)
10. [Errores: `try`, `catch`, `throw`](#errores-try-catch-throw)
11. [Eventos](#eventos)
12. [Módulos con `import`](#módulos-con-import)
13. [Tipos opcionales y anotaciones](#tipos-opcionales-y-anotaciones)
14. [Límites de ejecución](#límites-de-ejecución)
15. [Guía de estilo y trampas habituales](#guía-de-estilo-y-trampas-habituales)

## Primer programa

Guarda esto como `hola.cyn` y ejecútalo con `cyn run hola.cyn` (ver [herramientas](herramientas.md)):

```cyn
let nombre = "mundo"
print("Hola, " + nombre)   // → Hola, mundo
```

Dentro de un juego, un script es una **clase** cuyo nombre se asigna a una entidad de la escena; el motor llama a sus métodos `onReady` y `onUpdate`:

```cyn
class Main extends Node2D {
    func onReady() {
        print("Hola desde CYN")
    }
}
```

## Comentarios y sintaxis básica

```cyn
// comentario de una línea
# también es un comentario de una línea
/* comentario
   de varias líneas */
```

- Los bloques usan llaves `{ ... }`. La indentación no importa.
- No hace falta `;` al final de la línea. Puedes usarlo para poner varias sentencias en una línea: `a = 1; b = 2`.
- Los nombres distinguen mayúsculas de minúsculas. Pueden contener letras (también acentuadas), dígitos y `_`, y no pueden empezar por dígito.
- Palabras reservadas: `import class extends func var let const if else while for in return break continue true false null try catch throw finally new self super emit on private static and or not as`.

## Variables y constantes

| Palabra | Significado |
|---|---|
| `var` | Variable: se puede reasignar. |
| `let` | Valor fijo: no se puede reasignar (error `S002`). Requiere valor inicial. |
| `const` | Igual que `let`. Por convención se usa en MAYÚSCULAS. |

```cyn
var vida = 100
let nombre = "Ana"
const GRAVEDAD = 900

vida = vida - 10
vida -= 10            // también: += *= /= %=
print(vida)           // → 80
```

Reasignar un `let`/`const` se detecta **antes de ejecutar**: `cyn check` lo marca como `S002`.

Las variables declaradas en el nivel superior de un archivo son **globales** y las ven los demás scripts del proyecto (así comparte estado la plantilla de plataformas: `score`, `lives`…).

## Tipos de datos

| Tipo | Ejemplo | Notas |
|---|---|---|
| `Int` | `42`, `1_000_000` | Entero de 64 bits. Se detecta el desbordamiento (`R084`). |
| `Float` | `3.14`, `1e3`, `2.0` | Decimal de 64 bits. |
| `Bool` | `true`, `false` | |
| `String` | `"hola\n"` | Escapes: `\n \t \r \0 \" \\`. Las cadenas van entre comillas dobles. |
| `Array` | `[1, 2, 3]` | Lista ordenada y mutable. |
| `Dict` | `{"a": 1, "b": 2}` | Diccionario que conserva el orden de inserción. |
| `Func` | `func(a) { return a }` | Las funciones son valores. |
| `null` | `null` | Ausencia de valor. |

`type(valor)` devuelve el nombre del tipo como texto:

```cyn
print(type(1), type(1.5), type("s"), type([]), type({}), type(null), type(true))
// → Int Float String Array Dict Null Bool
```

### Verdadero y falso

Se consideran **falsos**: `null`, `false`, `0`, `0.0` y `""`. Todo lo demás es verdadero (incluidos los arrays y diccionarios vacíos).

### Conversión

```cyn
print(int("42"), float("1.5"), int(3.9), str(5) + "!")   // → 42 1.5 3 5!
```

`int("abc")` lanza el error `R100`. Convierte los `Float` a `Int` truncando (`int(3.9)` es `3`) o con `floor`, `ceil` y `round`.

## Operadores

| Categoría | Operadores |
|---|---|
| Aritméticos | `+ - * / %` |
| Comparación | `== != < > <= >=` |
| Lógicos | `and`/`&&`, `or`/`||`, `not`/`!` (cortocircuito) |
| Asignación | `= += -= *= /= %=` |
| Nulo | `a ?? b` (usa `b` solo si `a` es `null`) |
| Rango | `0..5` (de 0 a 4: el final **no** se incluye) |

Detalles que conviene saber:

```cyn
print(7 / 2, 7 % 2, 7.0 / 2, 2 + 3 * 4)    // → 3 1 3.5 14   (Int / Int es división entera)
print("Vida: " + 100, "a" + 1.5)           // → Vida: 100 a1.5   (+ con un texto concatena)
print(null ?? "por defecto", 0 ?? "x")     // → por defecto 0   (?? solo mira null, no 0 ni "")
print(1 == 1.0, [1, 2] == [1, 2])          // → true true       (arrays se comparan por contenido)
```

- Dividir entre cero lanza `R085`, también con decimales.
- No hay operador ternario `?:`; usa `if` / `else`.
- No hay interpolación `"{x}"`: concatena con `+` o usa `join`.

## Control de flujo

```cyn
if vida > 50 {
    print("fuerte")
} else if vida > 0 {
    print("herido")
} else {
    print("muerto")
}
```

La condición no lleva paréntesis y las llaves son obligatorias.

```cyn
var n = 0
while n < 3 {
    n += 1
    if n == 2 { continue }      // salta a la siguiente vuelta
    print("n", n)               // → n 1  /  n 3
}

for i in 0..3 { print(i) }              // → 0 1 2
for c in "hola" { print(c) }            // recorre los caracteres
for item in [10, 20] { print(item) }    // recorre los elementos
for k in {"a": 1, "b": 2} { print(k) }  // recorre las CLAVES de un diccionario
```

`break` sale del bucle más cercano. Usar `break` o `continue` fuera de un bucle es el error `S041`.

## Funciones

```cyn
func saluda(quien: String = "mundo", veces: Int = 1) -> String {
    return "hola " + quien
}
print(saluda(), saluda("Ana"))     // → hola mundo hola Ana
```

- Los parámetros pueden tener **tipo** (`quien: String`) y **valor por defecto**. Ambos son opcionales.
- `-> Tipo` declara el tipo de retorno. Si una función declara retorno pero algún camino no devuelve nada, `cyn check` avisa (`S030`).
- Llamar con un número incorrecto de argumentos lanza `R071`.
- Una función sin `return` devuelve `null`.

### Funciones anónimas y cierres

Las funciones son valores y **capturan** las variables de su entorno:

```cyn
let doble = func(a) { return a * 2 }
print(doble(4))                                       // → 8
print([1, 2, 3].map(func(a) { return a * a }))        // → [1, 4, 9]

func contador() {
    var c = 0
    return func() { c += 1; return c }
}
let sig = contador()
sig()
print(sig())                                          // → 2
```

## Arrays, diccionarios y texto

La lista completa de métodos está en la [biblioteca estándar](biblioteca-estandar.md). Resumen de uso:

```cyn
let arr = [3, 1, 2]
arr.push(4)
print(arr, arr.length, arr.first, arr.last, arr.contains(2), arr.indexOf(9))
// → [3, 1, 2, 4] 4 3 4 true -1
print(arr.sort(), arr.join("-"), arr.filter(func(v) { return v > 2 }))
// → [1, 2, 3, 4] 3-1-2-4 [3, 4]
```

> **Ojo:** `sort()` y `reverse()` devuelven un array **nuevo** y no modifican el original. `arr[0]` indexa desde 0 y los índices negativos **no** existen (`arr[-1]` es el error `R082`).

```cyn
let d = {"a": 1, "b": 2}
d["c"] = 3
print(d, d.keys(), d.has("a"), d["zz"])    // → {"a": 1, "b": 2, "c": 3} ["a", "b", "c"] true null
```

Leer una clave que no existe devuelve `null` (no es un error). Las claves pueden ser textos, enteros o booleanos; otras claves lanzan `R081`.

```cyn
let s = "  Hola Mundo "
print(s.trim().upper(), s.trim().substring(0, 4), s.contains("Mundo"))
// → HOLA MUNDO Hola true
```

## Clases y herencia

```cyn
class Animal {
    var nombre: String = ""
    var sonido = "..."
    private var secreto = 42

    func init(n) { nombre = n }                  // constructor
    func habla() { print(nombre + " dice " + sonido) }
    func revela() { return secreto }
    static func crear(n) { return new Animal(n) }
}

class Perro extends Animal {
    func init(n) {
        super.init(n)                            // llama al constructor de la clase base
        sonido = "guau"
    }
    func habla() {
        super.habla()
        print("(mueve la cola)")
    }
}

let p = new Perro("Rex")
p.habla()
// → Rex dice guau
// → (mueve la cola)
print(instanceOf(p, Animal), type(p))     // → true Perro
print(Animal.crear("Gato").nombre)        // → Gato
```

Reglas:

- Se instancia con `new Clase(args)`. El constructor es el método `init`. Si la clase no define `init` y pasas argumentos, es el error `R020`.
- Dentro de un método puedes usar los campos y métodos propios **sin** `self.` (`nombre`), aunque `self.nombre` también vale. Usa `self.` si un parámetro tiene el mismo nombre que un campo.
- `super.metodo(...)` llama a la versión de la clase base.
- `private` oculta un campo o método fuera de la clase (acceder desde fuera es `R005`). `static` crea métodos que se llaman sobre la clase (`Animal.crear`).
- Un campo con tipo **debe** tener valor inicial compatible: `var nombre: String` sin valor es `null` y falla con `R030`. Escribe `var nombre: String = ""` o `var nombre: String? = null`.
- `let`/`const` también valen como campos y los vuelven inmutables (`R002`).
- `instanceOf(objeto, Clase)` comprueba la clase, incluyendo la herencia.

### Clases del motor

En un juego, los scripts extienden clases que pone el motor:

| Clase base | Úsala para |
|---|---|
| `Node2D` | Cualquier entidad con posición (monedas, interruptores, controladores). |
| `Character2D` | Entidades con cuerpo físico: añade `velocity`, `isGrounded`, `moveAndSlide(delta)`. |

Los miembros heredados (`position`, `velocity`, `destroy()`…) están en la [API del motor](api-del-motor.md#miembros-de-una-entidad-self-scenefind-other-en-colisiones).

## Errores: `try`, `catch`, `throw`

```cyn
try {
    throw "boom"
} catch e {
    print("capturado:", e)       // → capturado: boom
} finally {
    print("siempre")             // → siempre
}

try { var z = 1 / 0 } catch (err) { print(err) }    // → División por cero
```

- `throw` acepta cualquier valor (texto, número, diccionario…).
- `catch` recibe el valor lanzado, o el **mensaje** del error si lo produjo el propio lenguaje.
- `finally` se ejecuta siempre. Un `try` necesita `catch` o `finally` (`P004`); sin `catch`, el error sigue propagándose después del `finally`.
- Un `throw` que nadie captura termina el script con el error `R200`.
- `assert(condicion, "mensaje")` lanza si la condición es falsa. Es la base de las pruebas con `cyn test`.
- Los errores de **límite** (`R900`, `R901`) no se pueden capturar con `catch`: ver [límites](#límites-de-ejecución).

## Eventos

Un script puede suscribirse a eventos con `on` y lanzarlos con `emit`:

```cyn
on ping(a) { print("ping", a) }
emit ping(7)                      // → ping 7
```

Hay un bus equivalente, accesible como funciones, que sirve para comunicar scripts distintos:

```cyn
Events.on("puntos", func(v) { print("puntos", v) })
Events.emit("puntos", 9)          // → puntos 9
Events.clear()                    // quita todos los oyentes
```

## Módulos con `import`

`import` carga otro archivo `.cyn` del proyecto una sola vez:

```cyn
import scripts.utilidades
```

Si el módulo no existe se produce `R060`. Los nombres que empiezan por `cyn.` (`cyn.core`, `cyn.math`, `cyn.collections`, `cyn.events`, `cyn.time`) están integrados y no hacen nada: todo su contenido ya está disponible.

En un juego de Cynaxia Engine **no necesitas** `import`: el motor carga todos los `.cyn` de `scripts/` y las clases y globales de unos archivos se ven desde otros.

## Tipos opcionales y anotaciones

Los tipos son opcionales, pero ayudan a detectar fallos pronto:

```cyn
var x: Int = 5
var y: Float = 2          // un Int se acepta donde se espera Float (y vale 2.0)
var talvez: String? = null   // el ? permite null
```

- Tipos integrados: `Int Float Bool String Array Dict Any Func Void Null`. Los nombres de clase también son tipos. `Array<Int>` se acepta sintácticamente.
- Un literal de tipo incorrecto se detecta antes de ejecutar (`S051`). Asignar `null` a un tipo no opcional es `S050`.
- En tiempo de ejecución, asignar un valor de tipo incorrecto a una variable, campo o parámetro tipado es `R030`.
- `Any` desactiva la comprobación.

## Límites de ejecución

Para que un script defectuoso no cuelgue el juego, el intérprete aplica límites:

| Límite | Valor | Error |
|---|---|---|
| Pasos de ejecución por llamada | 50 000 000 | `R900` (posible bucle infinito) |
| Tiempo | 30 s | `R901` |
| Profundidad de llamadas anidadas | 200 | `R902` (recursión infinita) |
| Elementos de un array | 5 000 000 | `R903` |
| Tamaño de un texto | 10 000 000 bytes | `R904` |

Además, el motor limita las entidades (10 000) y los temporizadores (1 000) que puede crear un script (`R905`).

## Guía de estilo y trampas habituales

- Nombres: `CamelCase` para clases, `camelCase` para variables, funciones y métodos, `MAYÚSCULAS` para constantes.
- Prefiere `let`/`const` y solo usa `var` cuando vayas a reasignar.
- Los campos de las clases del motor se leen y escriben directamente: `position.x += 10 * delta`.
- Multiplica los movimientos por `delta` (segundos del último frame) para que no dependan de los FPS.
- `"5" + 1` es `"51"` (concatena), pero `"5" * 2` es un error: convierte antes con `int("5")`.
- `Int / Int` trunca: usa `7.0 / 2` o `float(a) / b` para obtener decimales.
- Una función que devuelve `null` en un camino y un número en otro dará errores lejos del origen; declara el retorno (`-> Int`) y deja que `cyn check` te avise.
- Cada error tiene un código y una explicación en [errores.md](errores.md).
