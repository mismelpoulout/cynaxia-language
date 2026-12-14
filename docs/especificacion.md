# Especificación del lenguaje CYN

**Versión del lenguaje: 0.1** · Estado: borrador de trabajo, estable en la práctica (la implementación de referencia y la [suite de conformidad](../conformance/README.md) la cumplen).

CYN es un lenguaje de programación. **No está ligado a Swift ni a ningún motor**: este documento define lo que una implementación debe hacer, de forma que cualquiera pueda escribir un intérprete o compilador de CYN en otro lenguaje (C, Rust, Kotlin, C#, JavaScript, Python…) y para otra plataforma (Android, Windows, Linux, web…). La implementación de referencia está escrita en Swift y vive en este repositorio (`Sources/CYNLanguage`).

> **Cómo leer este documento.** *Debe* / *no debe* indican requisitos obligatorios para declararse conforme. *Puede* indica libertad. Las secciones marcadas **(informativo)** explican, pero no obligan. Si la especificación y la implementación de referencia discrepan, es un **fallo que hay que corregir en uno de los dos**: abre un *issue*.

Índice: [1. Alcance](#1-alcance-y-conformidad) · [2. Léxico](#2-estructura-léxica) · [3. Gramática](#3-gramática) · [4. Valores](#4-valores-y-tipos) · [5. Expresiones](#5-expresiones) · [6. Sentencias](#6-sentencias) · [7. Ámbitos y funciones](#7-ámbitos-funciones-y-cierres) · [8. Clases](#8-clases) · [9. Excepciones](#9-errores-y-excepciones) · [10. Tipos](#10-anotaciones-de-tipo) · [11. Eventos](#11-eventos) · [12. Módulos](#12-módulos) · [13. Biblioteca](#13-biblioteca-estándar) · [14. Diagnósticos](#14-diagnósticos) · [15. Límites](#15-límites-de-ejecución) · [16. Anfitrión](#16-interfaz-con-el-anfitrión) · [17. Definido por la implementación](#17-definido-por-la-implementación)

## 1. Alcance y conformidad

Una implementación es **conforme al Núcleo** si:

1. Acepta y ejecuta todo programa válido según esta especificación con el comportamiento descrito.
2. Rechaza los programas inválidos con los diagnósticos de la [sección 14](#14-diagnósticos).
3. Pasa la [suite de conformidad](../conformance/README.md) (`conformance/run.sh <ejecutable>`), cuyo contrato de línea de comandos es `ejecutable run archivo.cyn`.

Los módulos de un motor de juegos (`Input`, `Scene`, `Audio`…) **no forman parte del Núcleo**: los aporta el *anfitrión* ([sección 16](#16-interfaz-con-el-anfitrión)). La referencia de lo que ofrece Cynaxia Engine está en [api-del-motor.md](api-del-motor.md); una implementación puede ofrecer otros módulos.

## 2. Estructura léxica

El código fuente es texto **UTF-8**. Las fases son: caracteres → *tokens* → gramática.

**Espacio en blanco:** espacio, tabulador, retorno de carro y salto de línea. Los saltos de línea importan solo en dos casos ([§3.3](#33-reglas-de-saltos-de-línea)).

**Comentarios:** `// …` y `# …` hasta fin de línea; `/* … */` en bloque, **sin anidar**. Un bloque sin cerrar es el error `E001`.

**Identificadores:** empiezan por letra ASCII, `_` o cualquier byte ≥ 0x80 (letras de otros alfabetos), y continúan con esos o dígitos. Distinguen mayúsculas.

**Palabras reservadas** (no pueden ser identificadores):
`import class extends func var let const if else while for in return break continue true false null try catch throw finally new self super emit on private static and or not as`.
Tras un punto (`a.on`) o en `emit`/`on` se admite cualquier palabra como nombre de miembro/evento.

**Literales numéricos:**

- Entero: dígitos con `_` opcionales entre ellos: `42`, `1_000`. Si no cabe en 64 bits con signo es `E002`.
- Decimal: entero + `.` + **al menos un dígito** (`2.5`), y/o exponente (`1e3`, `2.5e-3`, `1E+2`). `1.` no es un decimal: el punto sería acceso a miembro.

**Literales de texto:** entre comillas dobles `"…"`, en una sola línea. Escapes: `\n` `\t` `\r` `\0` `\"` `\\`. Otro escape es `E004`; una comilla sin cerrar o un salto de línea dentro del texto es `E003`.

**Operadores y puntuación:** `... == != <= >= && || += -= *= /= %= -> .. ??` y `+ - * / % = < > ! ( ) { } [ ] , . : ; ?`. Cualquier otro carácter es `E005`.

## 3. Gramática

Notación EBNF: `{ x }` repetición, `[ x ]` opcional, `|` alternativa, `"x"` terminal.

### 3.1 Sentencias

```ebnf
programa     = { sentencia [ ";" ] } ;
bloque       = "{" { sentencia [ ";" ] } "}" ;

sentencia    = importar | declaracion | funcion | clase | si | mientras | para
             | "return" [ expr ] | "break" | "continue" | "throw" expr
             | intentar | emitir | suscribir | bloque | expr ;

importar     = "import" ident { "." nombre } ;
declaracion  = ( "var" | "let" | "const" ) ident [ ":" tipo ] [ "=" expr ] ;
funcion      = "func" ident parametros [ "->" tipo ] bloque ;
parametros   = "(" [ parametro { "," parametro } ] ")" ;
parametro    = ident [ ":" tipo ] [ "=" expr ] ;
clase        = "class" ident [ "extends" tipo ] "{" { miembro [ ";" ] } "}" ;
miembro      = { "private" | "static" } ( funcion | ( "var" | "let" | "const" ) ident [ ":" tipo ] [ "=" expr ] ) ;
si           = "if" expr bloque [ "else" ( si | bloque ) ] ;
mientras     = "while" expr bloque ;
para         = "for" ident "in" expr bloque ;
intentar     = "try" bloque [ "catch" [ "(" ident ")" | ident ] bloque ] [ "finally" bloque ] ;
emitir       = "emit" nombre [ "(" [ expr { "," expr } ] ")" ] ;
suscribir    = "on" nombre parametros bloque ;
tipo         = ident { "." ident } [ "<" tipo { "," tipo } ">" ] [ "?" ] ;
nombre       = ident | palabra-reservada ;
```

Restricciones que **no** expresa la EBNF:

- `let` y `const` *requieren* valor inicial (`P003`). `var` puede omitirlo (vale `null`).
- `try` necesita al menos `catch` o `finally` (`P004`).
- Un bloque sin cerrar es `P002`. Cualquier otra violación de la gramática es `P001`.
- Una sentencia que empieza por `func` seguido de un identificador es una **declaración**; si sigue `(`, es una expresión (función anónima).
- Una sentencia que empieza por `{` es un **bloque**, no un diccionario.

### 3.2 Expresiones

De **menor** a **mayor** precedencia (todos los binarios son asociativos por la izquierda salvo la asignación):

| Nivel | Operadores | Notas |
|---|---|---|
| 1 | `=` `+=` `-=` `*=` `/=` `%=` | Asociativa por la **derecha**. El destino debe ser identificador, `a.b` o `a[i]` (`P005`). |
| 2 | `??` | Coalescencia de nulo. **Menor** precedencia que `\|\|`. |
| 3 | `\|\|` `or` | |
| 4 | `&&` `and` | |
| 5 | `==` `!=` | |
| 6 | `<` `>` `<=` `>=` | |
| 7 | `..` | Rango, **no asociativo** (`a..b`). |
| 8 | `+` `-` | |
| 9 | `*` `/` `%` | |
| 10 | `-` `!` `not` (prefijos) | |
| 11 | `f(…)` `a[i]` `a.b` (postfijos) | |

```ebnf
primaria = entero | decimal | texto | "true" | "false" | "null" | ident | "self" | "super"
         | "(" expr ")"
         | "[" [ expr { "," expr } [ "," ] ] "]"
         | "{" [ expr ":" expr { "," expr ":" expr } [ "," ] ] "}"
         | "new" ident { "." ident } "(" [ args ] ")"
         | "func" parametros [ "->" tipo ] bloque ;
```

### 3.3 Reglas de saltos de línea

- No hay terminador de sentencia obligatorio. `;` es opcional y separa sentencias en una misma línea.
- Un `(` o un `[` **en una línea nueva** no continúa la expresión anterior (no es una llamada ni un índice).
- `return` seguido de salto de línea, `}`, `;` o fin de archivo no lleva valor.

## 4. Valores y tipos

| Tipo | Descripción |
|---|---|
| `Null` | El valor `null`. |
| `Bool` | `true` / `false`. |
| `Int` | Entero de **64 bits con signo**. |
| `Float` | Decimal de **64 bits IEEE-754**. |
| `String` | Texto Unicode inmutable. |
| `Array` | Secuencia mutable. **Semántica de referencia** (alias). |
| `Dict` | Diccionario mutable que **conserva el orden de inserción**. Semántica de referencia. |
| `Function` | Función con cierre (lambda, función con nombre o método ligado). |
| Objeto | Instancia de una clase. Semántica de referencia. |
| Clase | La clase como valor. |

`type(v)` devuelve: `Null`, `Bool`, `Int`, `Float`, `String`, `Array`, `Dict`, `Function`, el nombre de la clase para un objeto, y `Class<Nombre>` para una clase. Los módulos del anfitrión devuelven su propio nombre (`Math`).

### 4.1 Valor de verdad

Son **falsos**: `null`, `false`, `0`, `0.0` y `""`. Todo lo demás es verdadero, incluidos `[]` y `{}`.

### 4.2 Igualdad (`==`, `!=`)

- `Int` y `Float` se comparan por valor numérico (`1 == 1.0`).
- `String`, `Bool`, `Null`: por valor. Los textos se comparan por **equivalencia canónica** Unicode: `é` precompuesta es igual a `e` + acento combinante, también como clave de diccionario.
- `Array`: por **contenido**, elemento a elemento y recursivamente.
- `Dict`, objeto, función y clase: por **identidad** (la misma referencia).
- Valores de tipos distintos son siempre distintos (`0 == false` es `false`, `null == false` es `false`).

### 4.3 Representación textual (`print`, `str`, concatenación)

| Valor | Texto |
|---|---|
| `null`, `true`, `false` | `null`, `true`, `false` |
| `Int` | Decimal, sin separadores: `-42` |
| `Float` entero con \|x\| < 1e15 | Con un decimal: `3.0`, `-2.0` |
| `Float` en otro caso | La representación decimal **más corta que reproduce el mismo valor** (`0.5`, `0.30000000000000004`). El formato exacto de exponentes es [definido por la implementación](#17-definido-por-la-implementación). |
| `NaN`, `±∞` | `nan`, `inf`, `-inf` |
| `String` | El propio texto; **dentro** de un array o dict, entre comillas dobles (sin escapar su contenido) |
| `Array` | `[a, b, c]` con los elementos en su forma entre comillas |
| `Dict` | `{"k": v, "k2": v2}` en orden de inserción |
| Función | `<func nombre>` |
| Objeto | `<NombreClase>` |

`print(a, b, c)` escribe los textos separados por **un espacio** y termina con un salto de línea.

## 5. Expresiones

### 5.1 Aritmética

- **Int ∘ Int**: `+ - *` con **detección de desbordamiento** (`R084`; nunca se envuelve). `/` es la **división entera que trunca hacia cero** (`-7 / 2 == -3`); `%` es el resto con el **signo del dividendo** (`-7 % 3 == -1`, `7 % -3 == 1`). Dividir o `%` por cero es `R085`.
- Si **algún operando es `Float`**, ambos se convierten a `Float` y el resultado es `Float`. `%` es `fmod`. `x / 0.0` también es `R085` (no se produce `inf`).
- Con una cadena en cualquiera de los lados, `+` **concatena** usando la [representación textual](#43-representación-textual-print-str-concatenación) del otro operando: `"a" + 1` es `"a1"`, `"x" + null` es `"xnull"`.
- `Array + Array` crea un array nuevo con la concatenación.
- Cualquier otra combinación (`true + 1`, `"a" * 2`, `[] - 1`) es `R080`.

### 5.2 Comparación

`< > <= >=` operan sobre dos números (Int/Float mezclables) o dos `String`. Los textos se comparan lexicográficamente; la ordenación de caracteres no ASCII es [definida por la implementación](#17-definido-por-la-implementación). Otras combinaciones son `R080`.

### 5.3 Lógicos y coalescencia

- `&&`/`and` y `||`/`or` **cortocircuitan** y devuelven uno de sus operandos (no un `Bool`): `a && b` es `a` si `a` es falso, y `b` en otro caso; `a || b` es `a` si `a` es verdadero, y `b` en otro caso.
- `!`/`not` devuelve siempre `Bool`.
- `a ?? b` es `b` **solo si `a` es `null`** (no si es `0`, `""` o `false`).

### 5.4 Rangos

`a..b` exige dos enteros (`R050`) y produce un **`Array`** con `a, a+1, …, b-1` (el final **no** se incluye). Si `b ≤ a` es el array vacío.

### 5.5 Indexación y miembros

- `array[i]`: `i` entero en `0 … length-1`; fuera de rango es `R082` (**no hay índices negativos**).
- `dict[k]`: `null` si no existe la clave. Las claves deben ser `String`, `Int` o `Bool` (`R081`).
- `string[i]`: devuelve el carácter en `i` como `String`, con las mismas reglas de rango. Los textos son inmutables: asignar `s[i] = …` es `R083`.
- Indexar cualquier otro tipo, o con un índice de tipo incorrecto, es `R083`.
- `a.m` sobre `null` es `R006`. Un miembro inexistente es `R004`.

### 5.6 Llamadas

`f(args)` evalúa los argumentos de izquierda a derecha. Pasar más argumentos de los parámetros, o menos de los **obligatorios** (sin valor por defecto), es `R071`. Llamar a algo que no es función ni clase es `R070`. Los parámetros por defecto se evalúan **en cada llamada**.

## 6. Sentencias

- **`var` / `let` / `const`**: declaran en el ámbito actual. `let` y `const` son idénticos: el nombre no puede reasignarse (`S002` si se detecta antes de ejecutar; `R002` en ejecución). El contenido de un array o dict sí puede mutar.
- **`if`**, **`while`**: la condición se evalúa por su [valor de verdad](#41-valor-de-verdad). Las llaves son obligatorias.
- **`for x in coleccion`**: recorre un `Array` (elementos), un `String` (caracteres), un `Dict` (**claves**, en orden) o un rango. Otra cosa es `R051`. La variable es nueva en cada vuelta. Iterar sobre una colección que se modifica durante el bucle no está definido.
- **`break` / `continue`**: solo dentro de un bucle (`S041`).
- **`return`**: solo dentro de una función (`S040`); una función sin `return` devuelve `null`.

## 7. Ámbitos, funciones y cierres

- El ámbito es **léxico** y por bloque. Un nombre declarado en un bloque interior **oculta** al exterior.
- Las **declaraciones `func` y `class` se elevan** (*hoisting*) a lo alto de su bloque: pueden usarse antes de aparecer en el texto. Las variables no.
- Las variables del nivel superior del programa son **globales** y visibles desde las funciones.
- Las funciones son valores de primera clase y **capturan por referencia** las variables de su entorno: un cierre ve las modificaciones posteriores a las variables que captura.
- Un método extraído (`let m = obj.metodo`) queda **ligado** a su objeto.
- La recursión está permitida hasta el [límite de profundidad](#15-límites-de-ejecución).

## 8. Clases

- `class A extends B { … }` declara una clase. `B` debe existir (`S060`/`R041`) y no puede ser la propia clase (`S061`). Los campos y métodos no pueden repetirse (`S062`/`S063`).
- **Instanciación** `new A(args)`: se crea el objeto, se inicializan los **campos** con sus valores por defecto (primero los de la clase base, de la más lejana a la más cercana; en el orden de declaración) y después se llama a `init(args)` si existe. Si la clase no tiene `init` y se pasan argumentos es `R020`.
- **Resolución de nombres dentro de un método:** primero los ámbitos locales (parámetros, variables), después los **miembros de `self`** (campos y métodos, incluidos los heredados) y por último los globales. `self.x` accede explícitamente al miembro.
- `super.metodo(args)` invoca la versión de la clase base (`R003`/`R004` si no es posible).
- **`private`**: el miembro solo es accesible desde métodos de su propia clase **y de sus subclases** (se comporta como «protegido»). Acceder desde fuera es `R005`.
- **`static`**: el método se invoca sobre la clase (`A.metodo()`), no sobre instancias.
- Un campo declarado con `let`/`const` es inmutable tras su inicialización (`R002`).
- `instanceOf(obj, Clase)` es verdadero si `obj` es instancia de `Clase` **o de una subclase**.

## 9. Errores y excepciones

- `throw expr` lanza **cualquier valor**.
- En `try { A } catch e { B } finally { C }`:
  1. Si `A` termina normalmente, se ejecuta `C` y se continúa.
  2. Si `A` lanza, y hay `catch`, `e` queda enlazada al valor lanzado y se ejecuta `B`. Si `A` produjo un **error de ejecución** (códigos `R…`), `e` es un `String` con su mensaje.
  3. **`finally` se ejecuta siempre**, también con `return`, `break` o `continue` dentro de `try`/`catch`, o si `catch` lanza otra excepción.
  4. **Un `try` sin `catch` no captura nada**: tras ejecutar `finally`, la excepción **sigue propagándose**.
- Los errores `R900` y `R901` (límites de pasos y de tiempo) **no pueden capturarse**.
- Una excepción que llega al nivel superior detiene el programa y produce el diagnóstico `R200`.
- `assert(cond, msg)` lanza `msg` (o `"Aserción fallida"`) si `cond` es falsa.

## 10. Anotaciones de tipo

Los tipos son opcionales. Nombres predefinidos: `Int Float Bool String Array Dict Any Func Function Void Null`, más cada clase declarada. `T?` admite además `null`. Los argumentos (`Array<Int>`) se aceptan sintácticamente.

- **Estático** (antes de ejecutar): tipo desconocido `S010`; literal de tipo incorrecto `S051`; `null` para un tipo no opcional `S050`; función con retorno declarado cuyos caminos no siempre retornan, **aviso** `S030`.
- **En ejecución:** asignar a una variable, campo o parámetro tipado, o devolver de una función con tipo de retorno, un valor de tipo incorrecto es `R030`. `Int` es aceptado donde se espera `Float` y se **convierte** a `Float`. `Any` no comprueba nada. Un campo tipado **sin valor** vale `null` y falla con `R030` salvo que sea opcional.

## 11. Eventos

`on nombre(params) { … }` registra un manejador **global** para el evento `nombre`. `emit nombre(args)` llama a todos los manejadores de ese evento **en orden de registro**; emitir un evento sin manejadores no hace nada. `Events.on(nombre, f)`, `Events.emit(nombre, …)` y `Events.clear()` ofrecen lo mismo como funciones; `clear` elimina todos los manejadores.

## 12. Módulos

`import a.b.c` carga el archivo del módulo **una sola vez**. Los nombres que empiezan por `cyn.` (`cyn.core`, `cyn.math`, `cyn.collections`, `cyn.events`, `cyn.time`) están **integrados** y no hacen nada. Un módulo no encontrado es `R060`. Cómo se localizan los módulos de usuario lo decide el anfitrión.

## 13. Biblioteca estándar

El Núcleo exige las funciones, módulos y métodos descritos en [biblioteca-estandar.md](biblioteca-estandar.md): `print str int float type len abs floor ceil round sqrt max min clamp instanceOf assert`, `Math`, `Events`, y los métodos de `Array`, `Dict` y `String`. Detalles que fija la especificación:

- `round` redondea **desde la mitad alejándose de cero** (`round(2.5) == 3`, `round(-2.5) == -3`); `floor`, `ceil` y `round` devuelven `Int`.
- `int(x)` trunca hacia cero; acepta `Int`, `Float`, `Bool` y `String` numérico, y falla con `R100` en otro caso.
- `s.contains("")` es `false`; `s.replace("", x)` devuelve `s` sin cambios; `split` conserva las partes vacías.
- `floor`, `ceil`, `round` e `int` de un valor infinito, `NaN` o fuera de 64 bits fallan con `R100`; `abs` o `-` del entero mínimo, y dividirlo por `-1`, con `R084`.
- `sort()` y `reverse()` devuelven un array **nuevo**; `push`, `pop`, `insert`, `removeAt` y `clear` modifican el original.
- `String.length` cuenta **caracteres** (grupos de grafemas extendidos de Unicode), no bytes.
- `Math.randomInt(lo, hi)` incluye ambos extremos; `Math.random()` está en `[0, 1)`. El generador y su secuencia con una semilla dada son [definidos por la implementación](#17-definido-por-la-implementación).

## 14. Diagnósticos

Un diagnóstico tiene **gravedad** (`error` o `warning`), **código**, **mensaje**, archivo, **línea** y **columna** (ambas desde 1; `0` = desconocida).

**Fases y obligaciones:**

1. **Léxica y sintáctica** (`E…`, `P…`) y **semántica estática** (`S…`) se realizan **antes de ejecutar nada**. Si hay algún `error`, el programa **no debe ejecutarse** (ni producir salida). Los `warning` (`S020`, `S030`) no impiden la ejecución.
2. Los errores `E`, `P` y `S` *deben* informar la **línea correcta**. Los `R` (ejecución) *deben* informar el código; la línea es *recomendada* pero no se comprueba.
3. La implementación *puede* informar varios errores. Se *recomienda* informar primero el que aparece antes en el texto; la suite solo comprueba que el primer error informado tenga el código y la línea esperados en programas con un único error.

Los códigos y su significado están en [errores.md](errores.md) y forman parte de esta especificación: una implementación debe usar **esos códigos** para esas situaciones (los textos de los mensajes son libres).

**Formato de texto recomendado** (lo que espera la suite de conformidad, en el flujo de error):

```
archivo.cyn:LINEA:COLUMNA: error[CODIGO]: mensaje
```

## 15. Límites de ejecución

Para que un programa defectuoso no cuelgue el anfitrión, una implementación *debe* imponer límites y fallar con estos códigos al superarlos: pasos de ejecución (`R900`, **no capturable**), tiempo (`R901`, no capturable), profundidad de llamadas (`R902`), tamaño de array o rango (`R903`) y tamaño de texto (`R904`). Valores de la referencia: 50 000 000 pasos, 30 s, profundidad 200, 5 000 000 elementos, 10 000 000 bytes. Una **recursión infinita** y un **bucle infinito** *deben* terminar con `R902` y `R900` respectivamente. Los valores concretos son ajustables por el anfitrión.

## 16. Interfaz con el anfitrión

El lenguaje se **incrusta**: el anfitrión (un motor de juegos, una herramienta, una aplicación) añade lo que el programa puede hacer. Una implementación *debe* permitir al anfitrión:

1. **Definir funciones nativas y módulos globales** (`Input`, `Scene`…), visibles como nombres globales e invocables con la sintaxis normal. Los miembros de un módulo se leen con `.`; las funciones nativas reciben una lista de valores y devuelven un valor o lanzan un error de ejecución (`R100` para argumentos inválidos).
2. **Declarar al comprobador estático** qué nombres globales, tipos y miembros heredados existen, para que no se marquen como `S001`/`S010`.
3. **Definir clases base** (`Node2D`, `Character2D`) que los scripts extienden.
4. **Llamar a métodos de objetos** del lenguaje (`onReady`, `onUpdate`…) y **leer y escribir sus campos** desde el anfitrión.
5. **Redirigir la salida** de `print`.
6. **Resolver `import`** con un cargador de módulos propio.
7. **Ajustar los límites** de ejecución.

La API concreta de cada una de estas capacidades es libre; la de la implementación de referencia está en [herramientas.md](herramientas.md#usar-el-lenguaje-como-librería-swift).

## 17. Definido por la implementación

La suite de conformidad **no depende** de lo siguiente; cada implementación decide:

- El **formato exacto de decimales con exponente** (`1e+20`, `1E20`…) y de decimales con muchos dígitos más allá de la regla de la [§4.3](#43-representación-textual-print-str-concatenación).
- El **generador de números aleatorios** y la secuencia producida por una semilla.
- La **ordenación de textos no ASCII** (`<`, `sort`).
- El **texto de los mensajes** de error y la **columna** de los errores de ejecución.
- La **línea** de los errores de ejecución producidos dentro de funciones nativas.
- El orden de iteración de colecciones **modificadas durante el recorrido**.
- Los **límites** concretos, mientras existan y usen los códigos de la [§15](#15-límites-de-ejecución).
