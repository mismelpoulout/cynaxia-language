# Biblioteca estándar

Todo lo que sigue forma parte del **lenguaje** y existe siempre, con o sin motor. Los módulos que añade el motor (`Input`, `Scene`, `Audio`…) están en la [API del motor](api-del-motor.md).

## Funciones globales

| Función | Descripción | Ejemplo |
|---|---|---|
| `print(...)` | Escribe los valores separados por espacios. | `print("x", 1)` → `x 1` |
| `str(v)` | Convierte cualquier valor a texto. | `str(5) + "!"` → `5!` |
| `int(v)` | A entero: trunca decimales, interpreta textos (`"42"`), `true` → 1. Falla con `R100` si no puede. | `int(3.9)` → `3` |
| `float(v)` | A decimal; también interpreta textos. | `float("1.5")` → `1.5` |
| `type(v)` | Nombre del tipo: `Int Float String Bool Array Dict Null` o el nombre de la clase. | `type([])` → `Array` |
| `len(v)` | Longitud de un texto, array o diccionario. | `len("abc")` → `3` |
| `abs(x)` | Valor absoluto (conserva `Int` si recibe `Int`). | `abs(-3)` → `3` |
| `floor(x)` `ceil(x)` `round(x)` | Redondeo a entero (`round(2.5)` → `3`). | `ceil(2.1)` → `3` |
| `sqrt(x)` | Raíz cuadrada (error si `x < 0`). | `sqrt(16)` → `4.0` |
| `max(a, b, ...)` `min(a, b, ...)` | Mayor / menor de dos o más números. | `max(1, 5, 3)` → `5` |
| `clamp(x, min, max)` | Limita `x` al rango. Devuelve `Int` si los tres son enteros. | `clamp(15, 0, 10)` → `10` |
| `instanceOf(obj, Clase)` | ¿Es `obj` instancia de la clase (o de una subclase)? | `instanceOf(p, Animal)` |
| `assert(cond, msg?)` | Lanza `msg` ("Aserción fallida" por defecto) si `cond` es falsa. | `assert(vida >= 0, "vida negativa")` |

Una llamada con argumentos incorrectos produce el error `R100` con el nombre de la función.

## `Math`

| Miembro | Descripción |
|---|---|
| `Math.pi` | π (3.14159…). |
| `Math.sin(x)` `cos(x)` `tan(x)` | Trigonometría, ángulos en **radianes**. |
| `Math.atan2(y, x)` | Ángulo (radianes) del vector `(x, y)`. |
| `Math.pow(base, exp)` | Potencia: `Math.pow(2, 10)` → `1024.0`. |
| `Math.sqrt(x)` | Raíz cuadrada. |
| `Math.lerp(a, b, t)` | Interpolación lineal: `a + (b - a) * t`. |
| `Math.random()` | Decimal aleatorio en `[0, 1)`. |
| `Math.randomInt(lo, hi)` | Entero aleatorio en `[lo, hi]` (ambos incluidos). |
| `Math.seed(n)` | Fija la semilla para obtener secuencias repetibles (útil en pruebas). |

Las funciones de `Math` devuelven siempre `Float`.

## Arrays

| Miembro | Descripción |
|---|---|
| `a.length` / `a.count` | Número de elementos (propiedad). |
| `a.isEmpty` | `true` si no tiene elementos (propiedad). |
| `a.first` / `a.last` | Primer / último elemento, o `null` si está vacío (propiedades). |
| `a.push(v)` | Añade al final (modifica el array). |
| `a.pop()` | Quita y devuelve el último (o `null`). |
| `a.insert(i, v)` | Inserta `v` en la posición `i` (`0 ≤ i ≤ length`). |
| `a.removeAt(i)` | Quita y devuelve el elemento `i` (`R082` si no existe). |
| `a.clear()` | Vacía el array. |
| `a.contains(v)` | ¿Contiene `v`? Compara por valor. |
| `a.indexOf(v)` | Posición de `v`, o `-1`. |
| `a.join(sep)` | Une los elementos en un texto: `[1,2].join("-")` → `1-2`. |
| `a.map(f)` | Array nuevo con `f(elemento)` de cada uno. |
| `a.filter(f)` | Array nuevo con los elementos para los que `f` es verdadero. |
| `a.each(f)` | Ejecuta `f(elemento)` para cada uno. |
| `a.sort(f?)` | Array **nuevo** ordenado. Sin `f` ordena números o textos; con `f(x, y)` debe devolver verdadero si `x` va antes que `y`. |
| `a.reverse()` | Array **nuevo** al revés. |

Además: `a[i]` lee y `a[i] = v` escribe (índices `0…length-1`), y `a + b` concatena dos arrays.

## Diccionarios

| Miembro | Descripción |
|---|---|
| `d[k]` / `d[k] = v` | Lee (o `null` si no existe) / escribe. Claves: texto, entero o booleano. |
| `d.count` / `d.length` | Número de claves. |
| `d.keys()` | Array con las claves, en orden de inserción. |
| `d.values()` | Array con los valores. |
| `d.has(k)` | ¿Existe la clave? |
| `d.remove(k)` | Quita la clave y devuelve su valor (o `null`). |

`for k in d { ... }` recorre las claves.

## Texto (`String`)

| Miembro | Descripción |
|---|---|
| `s.length` / `s.count` | Número de caracteres (propiedad). |
| `s.upper()` / `s.lower()` | Mayúsculas / minúsculas. |
| `s.trim()` | Quita espacios y saltos de línea de los extremos. |
| `s.contains(t)` | ¿Contiene el texto `t`? |
| `s.startsWith(t)` / `s.endsWith(t)` | Prefijo / sufijo. |
| `s.replace(a, b)` | Sustituye todas las apariciones de `a` por `b`. |
| `s.split(sep)` | Array de trozos; con `""` separa en caracteres. |
| `s.substring(desde, hasta)` | Trozo `[desde, hasta)` (`R082` si el rango es inválido). |

Los textos son inmutables: todos estos métodos devuelven un texto nuevo. `+` concatena, y los operadores `< > <= >=` comparan alfabéticamente.

## Funciones (`Func`)

`f.name` devuelve el nombre de una función como texto.

## `Events`

Bus de eventos para comunicar scripts:

| Miembro | Descripción |
|---|---|
| `Events.on(nombre, f)` | Registra `f` para el evento `nombre` (varios oyentes permitidos). |
| `Events.emit(nombre, ...args)` | Llama a todos los oyentes con los argumentos. |
| `Events.clear()` | Elimina todos los oyentes. |

Es equivalente a la sintaxis `on nombre(args) { ... }` / `emit nombre(args)` (ver la [guía](guia-del-lenguaje.md#eventos)).
