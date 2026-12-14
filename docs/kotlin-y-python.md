# CYN en Kotlin y Python

Además de la implementación de referencia en Swift, este repositorio incluye dos intérpretes nativos del Núcleo de CYN, sin dependencias:

| Implementación | Carpeta | Para qué | Suite de conformidad |
|---|---|---|---|
| Swift (referencia) | `Sources/CYNLanguage` | Cynaxia Engine, macOS, iOS | completa |
| Python (`cyn-runtime`, Python 3.12+) | [`python/`](../python) | Servidores (FastAPI), herramientas | completa |
| Kotlin (`com.cynaxia.cyn:runtime-android`, JVM 11+) | [`kotlin/`](../kotlin) | Android y JVM | completa |

El mismo archivo `.cyn` sirve en las tres. Así una regla de negocio se escribe una vez: el teléfono la usa para adaptar la interfaz y el servidor, que es quien decide, para autorizar.

## Python

```sh
pip install "git+https://github.com/mismelpoulout/cynaxia-language.git#subdirectory=python"
```

```python
from cyn import CynModule, CynError

reglas = CynModule.load("reglas.cyn", sha256=None)          # analiza y comprueba una vez
estado = reglas.call("siguiente", "PENDING", "accept")      # intérprete nuevo en cada llamada
estado = await reglas.acall("siguiente", "PENDING", "accept")  # sin bloquear el bucle de eventos
```

## Kotlin / Android

En el `settings.gradle.kts` de la app (compilación compuesta con una copia local de este repositorio):

```kotlin
includeBuild("../ruta/a/cynaxia-language/kotlin")
```

y en el módulo:

```kotlin
dependencies { implementation("com.cynaxia.cyn:runtime-android:0.1.0") }
```

También se puede publicar en Maven local con `./gradlew publishToMavenLocal`.

```kotlin
val reglas = CynModule(context.assets.open("reglas.cyn").bufferedReader().readText(), "reglas.cyn")
val estado = withContext(Dispatchers.Default) { reglas.call("siguiente", "PENDING", "accept") as String? }
```

Los módulos `.cyn` deben ir **empaquetados en la app**. No descargues ni ejecutes código remoto: Google Play lo prohíbe y abre una vía de ataque.

## Conversión de tipos

| CYN | Python | Kotlin (entrada → salida) |
|---|---|---|
| `Null` | `None` | `null` |
| `Bool` | `bool` | `Boolean` |
| `Int` (64 bits) | `int` (fuera de rango: `OverflowError`) | `Int`/`Long` → `Long` |
| `Float` | `float` | `Float`/`Double` → `Double` |
| `String` | `str` | `String` |
| `Array` | `list`, `tuple` → `list` | `List` |
| `Dict` | `dict` (claves `str`, `int`, `bool`) | `Map` → `Map` ordenado |
| — | Modelos Pydantic y dataclasses → `Dict` | — |

Funciones, clases y objetos **no salen** del script (`R030`), y ningún objeto arbitrario del anfitrión entra en él.

## Seguridad de ejecución

- Funciones nativas: solo las que el anfitrión registra con `natives={...}`. No hay acceso a archivos, red ni reflexión.
- Sin estado compartido: cada llamada ejecuta el módulo en un intérprete nuevo.
- Límites por defecto del anfitrión (`POLICY_LIMITS`): 200 000 pasos, 64 llamadas anidadas, 0,25 s, arrays de 10 000 elementos y textos de 200 000.
- Integridad: `sha256=` (Python) o `expectedSha256` (Kotlin) rechazan un módulo alterado.
- Ante cualquier `CynError`, una política de seguridad debe **denegar**.

**Qué no garantizan:** no hay un tope global de memoria (los límites son por colección y por texto), y el límite de tiempo se comprueba entre instrucciones. No es un aislamiento suficiente para ejecutar código de terceros no confiable: usa solo módulos propios.

## Qué es idéntico y qué no

Idéntico (lo comprueban `conformance/tests` y `conformance/host`, ejecutados por Python y Kotlin): sintaxis, diagnósticos y sus códigos, aritmética de 64 bits, igualdad, conversiones, texto, clases, excepciones y eventos.

Puede diferir:

- La secuencia de `Math.random`, el texto de los mensajes y la columna de los errores de ejecución.
- `String.length` en escrituras poco habituales: Python y Kotlin usan un subconjunto determinista de UAX #29 (no cubre jamo Hangul descompuesto ni `Prepend`).
- La unidad del límite de tamaño de texto: bytes (Swift), puntos de código (Python) o unidades UTF-16 (Kotlin).
- Fuera del alcance: las clases base del motor (`Node2D`, `Character2D`) y sus módulos. Python y Kotlin exponen funciones, no clases del anfitrión.
