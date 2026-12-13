# Códigos de error

Cada diagnóstico de CYN tiene un **código** (`P001`), una **gravedad** (`error` o `warning`), un mensaje y una posición `archivo:línea:columna`. Se muestran así:

```
b.cyn:23:18: error[R082]: Índice -1 fuera de rango (tamaño 4)
```

Estos códigos forman parte de la [especificación](especificacion.md#14-diagnósticos): toda implementación conforme debe usarlos.

La primera letra indica **cuándo** se detecta:

| Letra | Fase | Cuándo |
|---|---|---|
| `E` | Léxico | Al leer el texto (caracteres, cadenas, comentarios). |
| `P` | Sintaxis (*parser*) | Al leer la estructura. |
| `S` | Semántica (*checker*) | Antes de ejecutar: nombres, tipos, ámbitos. Lo que ves en VS Code mientras escribes. |
| `R` | Ejecución (*runtime*) | Mientras el script corre. Se pueden capturar con `try/catch`, salvo `R900` y `R901`. |
| `L` | Carga de escena | Al cargar una escena en el motor: scripts y propiedades de las entidades. |
| `V` | Proyecto | Validación del proyecto del motor (`cyn project validate`): escenas, referencias a scripts. |

## E — Léxico

| Código | Mensaje | Causa y solución |
|---|---|---|
| `E001` | Comentario de bloque sin cerrar | Falta el `*/` de un comentario `/* … */`. |
| `E002` | Entero fuera de rango | El número no cabe en 64 bits. Usa un decimal. |
| `E003` | String sin cerrar | Falta la comilla de cierre o el texto se partió en dos líneas. Usa `\n` para un salto de línea. |
| `E004` | Escape inválido | Solo existen `\n \t \r \0 \" \\`. |
| `E005` | Carácter inesperado | Un símbolo que CYN no usa (`@`, `$`, comillas simples…). |

## P — Sintaxis

| Código | Mensaje habitual | Causa y solución |
|---|---|---|
| `P001` | Se esperaba … pero se encontró … | Falta o sobra algo: un paréntesis, `{`, un nombre. El mensaje dice qué se esperaba. Mira también la línea anterior. |
| `P002` | Falta `}` para cerrar el bloque / la clase | Llaves sin cerrar. |
| `P003` | `let`/`const` requiere un valor inicial | `let x` sin `= valor`. Usa `var` si no lo tienes aún. |
| `P004` | `try` requiere `catch` o `finally` | Añade uno de los dos. |
| `P005` | Destino de asignación inválido | Solo se asigna a variables, miembros (`a.b = 1`) o índices (`a[0] = 1`). |

## S — Semántica (antes de ejecutar)

| Código | Gravedad | Mensaje | Causa y solución |
|---|---|---|---|
| `S001` | error | Variable no definida | Nombre mal escrito o declarado en otro ámbito. |
| `S002` | error | No se puede reasignar la constante | Era `let`/`const`: cámbialo a `var`. |
| `S010` | error | Tipo / clase desconocida | Tipo mal escrito o clase que no existe. |
| `S020` | aviso | Ya está declarado en este ámbito | Dos `var` con el mismo nombre en el mismo bloque. |
| `S030` | aviso | Declara retorno pero no todos los caminos retornan | Añade `return` en todas las ramas. |
| `S040` | error | `return` fuera de una función | |
| `S041` | error | `break`/`continue` fuera de un bucle | |
| `S050` | error | `null` no es válido para el tipo | Hazlo opcional: `String?`. |
| `S051` | error | Se esperaba un tipo y el valor es otro | `var x: Int = "a"`. |
| `S060` | error | Clase base desconocida | El `extends` apunta a una clase inexistente. |
| `S061` | error | Una clase no puede heredar de sí misma | |
| `S062` | error | Campo duplicado | |
| `S063` | error | Método duplicado | |
| `S070` | error | `self`/`super` solo es válido dentro de una clase | |

## R — Ejecución

| Código | Mensaje | Causa y solución |
|---|---|---|
| `R001` | Variable no definida | Igual que `S001`, descubierto al ejecutar. |
| `R002` | No se puede reasignar la constante / campo inmutable | |
| `R003` | `self`/`super` no disponible aquí | Usa `super.metodo(...)` dentro de un método de una clase con base. |
| `R004` | … no tiene el miembro / campo / método | Miembro inexistente o mal escrito. |
| `R005` | … es privado | Acceso a algo `private` desde fuera de la clase. |
| `R006` | Acceso a un miembro sobre `null` | La variable es `null` (p. ej. `Scene.find` no encontró la entidad). Comprueba antes: `if e != null { … }`. |
| `R007` | No se puede asignar a un miembro / es de solo lectura | |
| `R010` | `break` fuera de un bucle | |
| `R020` | La clase no define `init` y recibió N argumentos | Añade `func init(...)`. |
| `R030` | Tipo incorrecto | Valor de otro tipo en una variable, campo o parámetro tipado. Recuerda que un campo tipado sin valor es `null`. |
| `R040` / `R041` / `R042` | Clase ya definida / base desconocida / clase desconocida | |
| `R050` | El rango requiere enteros | `a..b` solo con `Int`. |
| `R051` | No se puede iterar sobre … | `for` solo recorre arrays, textos, diccionarios y rangos. |
| `R060` | Módulo no encontrado | El `import` no localiza el archivo. |
| `R070` | … no es invocable | Llamas a algo que no es una función. |
| `R071` | Espera N argumentos y recibió M | Número de argumentos incorrecto. |
| `R080` | Operador no aplicable | `"a" * 2`, `[] - 1`, `-"x"`… |
| `R081` | Clave de diccionario inválida | Solo texto, entero o booleano. |
| `R082` | Índice fuera de rango | Índices de `0` a `length-1`; sin índices negativos. |
| `R083` | No se puede indexar / asignar por índice | |
| `R084` | Desbordamiento de entero | El resultado no cabe en 64 bits. |
| `R085` | División por cero | También para `%` y con decimales. |
| `R100` | Argumentos inválidos en una función estándar | El mensaje indica qué esperaba (`Math.randomInt(lo, hi)`…). |
| `R200` | Error no capturado | Un `throw` que ningún `catch` atrapó. |
| `R900` | Límite de ejecución excedido | Probable bucle infinito. **No capturable.** |
| `R901` | Límite de tiempo excedido | **No capturable.** |
| `R902` | Desbordamiento de pila | Recursión infinita (más de 200 llamadas anidadas). |
| `R903` | Array / rango demasiado grande | |
| `R904` | Cadena demasiado grande | |
| `R905` | Límite del motor | Demasiadas entidades (10 000) o temporizadores (1 000) creados por scripts. |
| `X000` | Error interno | No debería ocurrir: abre un *issue* con el script que lo provoca. |

## L — Carga de escenas (motor)

| Código | Mensaje | Causa y solución |
|---|---|---|
| `L001` | Dependencia circular o clase base no encontrada | Una clase extiende otra que no existe o hay un ciclo de herencia. |
| `L002` | No hay cargador de escenas | El anfitrión no puede leer escenas. |
| `L003` | No se pudo cargar la escena | Archivo `.cynscene` dañado o ilegible; el mensaje incluye el motivo. |
| `L004` | Script '…' (entidad '…') no existe | La entidad usa un script que no se declaró: nombre mal escrito en el inspector o error de sintaxis en el `.cyn`. |
| `L005` | La clase debe extender Node2D o Character2D | Un script de entidad tiene que heredar de una clase del motor. |
| `L006` | No tiene la propiedad … | La escena guarda una propiedad que la clase del script no declara. |

## V — Validación del proyecto

`cyn project validate` y el botón *Ejecutar* del editor comprueban el proyecto antes de arrancar. Estas son las comprobaciones:

| Código | Significado |
|---|---|
| `V001` | La escena principal no existe en `scenes/`. |
| `V002` | Una entidad usa un script inexistente. |
| `V003` | Una textura referenciada no existe en `assets/`. |
| `V004` | Escena inválida (no se puede leer). |
| `V005` | `Scene.change` apunta a una escena que no existe. |

Por ejemplo, `V002` significa que una entidad de una escena usa un **script que no existe** (suele ser un error de sintaxis en el `.cyn`, que impide declarar la clase: arregla primero el error `P…`/`S…` y los `V…` desaparecerán).

## Sacar los diagnósticos en JSON

`cyn check archivo.cyn --json` y `cyn lint archivo.cyn --json` devuelven una lista con `severity`, `code`, `message`, `file`, `line` y `column` (líneas y columnas desde 1). Es lo que usa la extensión de VS Code.
