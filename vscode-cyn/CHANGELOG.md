# Changelog
## 0.2.1
- Corregidos los eventos del autocompletado: el motor llama a `onReady`, `onUpdate`, `onTriggerEnter` y `onCollisionEnter` (se quitaron `onTriggerExit` y `onCollision`, que no existen).
- Firmas de `abs`, `max`, `min` y `clamp` más precisas.
- Documentación completa en https://github.com/mismelpoulout/cynaxia-language/tree/main/docs
## 0.2.0
- Errores en vivo (`cyn lint`, con respaldo básico sin la herramienta).
- Autocompletado de módulos, `self.`, eventos, palabras clave y símbolos del proyecto.
- Hover, ayuda de parámetros, ir a definición y símbolos del documento.
- Guía de inicio, README ampliado y comandos nuevos.
## 0.1.0
- Primera versión: resaltado de sintaxis, configuración de lenguaje y snippets para `.cyn`.
