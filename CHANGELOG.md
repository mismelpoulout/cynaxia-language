# Changelog

## Sin publicar
- **Intérpretes para Python** (`python/`, `cyn-runtime`) **y Kotlin/Android** (`kotlin/`, `runtime-android`), con API de anfitrión, límites y verificación de integridad.
- Suite ampliada: categoría `interop`, casos de anfitrión compartidos y nuevas pruebas de desbordamiento.
- **Correcciones en la referencia Swift:** `-x`, `abs` y la división del entero mínimo, y `floor`/`ceil`/`round` de valores infinitos, dan diagnóstico en vez de abortar el proceso.
- Especificación: equivalencia canónica de textos, `contains("")`, `replace("", …)` y errores de rango en conversiones.
- Especificación formal del lenguaje (`docs/especificacion.md`) y guía para implementadores (`docs/implementar-cyn.md`): CYN pasa a ser un lenguaje abierto, con Swift como implementación de referencia.
- Suite de conformidad independiente de Swift (`conformance/`, 117 programas) y su ejecutor `conformance/run.sh`; integrada en `swift test`.
- **Corrección:** `try { … } finally { … }` sin `catch` ya no se traga la excepción: ejecuta `finally` y sigue propagándola. (Cambio interno en el AST: `Stmt.Kind.tryS` ahora lleva el cuerpo del `catch` como opcional.)
- Documentación: guía del lenguaje, biblioteca estándar, API del motor (generada), tutorial, códigos de error y herramientas.
- Video tutorial inicial (`docs/media/cyn-introduccion.mp4`) con su guion y scripts de generación.
- Extensión de VS Code 0.2.1: errores en vivo, autocompletado y ayuda; eventos del motor corregidos.

## 0.1.0
- Primera versión de la librería del lenguaje (lexer, parser, comprobador, formateador, intérprete, biblioteca estándar).
