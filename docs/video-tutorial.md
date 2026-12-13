# Video tutorial inicial

**[▶ Ver el video: `docs/media/cyn-introduccion.mp4`](media/cyn-introduccion.mp4)** (unos 7 min, español, 1280×720)

Presentación básica de CYN: qué es, cómo surgió, para qué sirve, cómo funciona y bajo qué licencia se distribuye. Está pensado como primer contacto antes de seguir el [tutorial escrito](tutorial-primer-juego.md).

## Contenido

| # | Tema |
|---|---|
| 1 | Portada |
| 2 | ¿Qué es CYN? |
| 3 | ¿Cómo surgió? |
| 4 | ¿Para qué sirve? |
| 5 | ¿Cómo funciona? (lexer → parser → checker → intérprete) |
| 6 | Un script es una clase (ejemplo y eventos del motor) |
| 7 | Dentro del editor |
| 8 | Herramientas |
| 9 | Código abierto: licencia y autoría |
| 10 | Siguientes pasos |

## Licencia y autoría

- **Licencia:** [MIT](../LICENSE). Puedes usar, copiar, modificar y distribuir el lenguaje, la extensión y este video, incluso en proyectos comerciales, conservando el aviso de copyright.
- **Autoría:** Copyright © 2026 mismelpoulout.
- **Repositorios:** [cynaxia-language](https://github.com/mismelpoulout/cynaxia-language) (lenguaje, extensión de VS Code, documentación) y [cynaxia-engine](https://github.com/mismelpoulout/cynaxia-engine) (motor y editor).

## Guion (narración)

### Diapositiva 1
Hola, y bienvenido al tutorial inicial de C Y N, el lenguaje de scripting de Cynaxia Engine. En unos minutos vas a saber qué es, cómo surgió, para qué sirve, cómo funciona, y bajo qué licencia puedes usarlo.

### Diapositiva 2
C Y N es un lenguaje de programación pequeño, pensado para escribir la lógica de videojuegos en dos dimensiones. Es orientado a objetos, usa llaves como Swift o JavaScript, y sus tipos son opcionales. Es el lenguaje de Cynaxia Engine, un motor dos de para macOS e iOS hecho con Swift y Metal. Pero C Y N es un lenguaje abierto: su comportamiento está definido en una especificación, y no depende de Swift. Sus archivos terminan en punto cyn.

### Diapositiva 3
¿Cómo surgió? El proyecto nació dentro del propio motor. El primer commit del repositorio, el once de diciembre de dos mil veintiséis, ya incluía el lenguaje, el núcleo del motor y la herramienta de línea de comandos. Después llegaron la plantilla de plataformas C Y N Adventure, el editor visual y el renderizador Metal. Para ponerlo a prueba se escribió un juego completo con él, llamado Umbra. Y hoy el lenguaje tiene su propia especificación abierta, una implementación de referencia en Swift, una suite de pruebas de conformidad, extensión para Visual Studio Code y documentación.

### Diapositiva 4
¿Para qué sirve? Para definir el comportamiento de cada entidad del juego: el jugador, los enemigos, las monedas, las puertas o la interfaz. Para reaccionar a eventos, como entrar en una zona, chocar con algo o pulsar un botón. Para controlar la cámara, el audio, las escenas, la iluminación y los datos guardados. Y también para probar tu lógica con pruebas automáticas, sin abrir el juego.

### Diapositiva 5
¿Cómo funciona? Tu código pasa por cuatro etapas. El lexer lo separa en palabras. El parser construye el árbol de la estructura. El checker revisa nombres, tipos y constantes, y te avisa de los errores antes de ejecutar. Y por último el intérprete ejecuta el script. Todo esto vive en una librería de Swift sin dependencias. El motor le añade sus propios módulos, como Input, Scene, Audio, Physics o Camera. Además, hay límites de seguridad para que un bucle infinito no congele el juego.

### Diapositiva 6
En C Y N, un script es una clase. Aquí ves un jugador que extiende Character2D. El motor llama automáticamente a métodos con nombres especiales: onReady, cuando la entidad se crea; onUpdate, en cada fotograma; onTriggerEnter, cuando algo entra en su zona; y onCollisionEnter, cuando choca. En este ejemplo, leemos el eje de entrada para mover al personaje, saltamos si se pulsa el botón y estamos en el suelo, y dejamos que el motor aplique la física.

### Diapositiva 7
Así se ve dentro del editor de Cynaxia Engine. Pulsas el botón Ejecutar y pruebas el juego sin salir del editor. Los errores de tus scripts aparecen en la pestaña Problemas, con el archivo y la línea.

### Diapositiva 8
Tienes varias herramientas. La herramienta cyn ejecuta, comprueba y formatea scripts, y valida y prueba proyectos completos. El editor te deja probar el juego con un clic. La extensión de Visual Studio Code te muestra errores mientras escribes, con autocompletado y ayuda. La implementación de referencia está escrita en Swift y puede usarse como librería, pero otras implementaciones son posibles.

### Diapositiva 9
C Y N es software de código abierto. Se distribuye con la licencia M I T: puedes usarlo, modificarlo y distribuirlo, incluso en proyectos comerciales, siempre que conserves el aviso de copyright. La autoría es de mismelpoulout, copyright dos mil veintiséis. El lenguaje y la extensión están en el repositorio cynaxia-language, y el motor y el editor en cynaxia-engine, ambos en GitHub. Se aceptan reportes y contribuciones, y cualquiera puede crear su propia implementación del lenguaje.

### Diapositiva 10
Para seguir, abre la carpeta docs del repositorio. Empieza con el tutorial de tu primer juego, y después lee la guía del lenguaje, la biblioteca estándar, la API del motor y la página de códigos de error. Si quieres llevar C Y N a otra plataforma, como Android, Windows o Linux, lee la especificación y la guía para implementadores, y usa la suite de conformidad para comprobar tu trabajo. Gracias por ver este video, y feliz programación.

## Regenerar el video

El video se genera por código: diapositivas con Pillow, voz con `say` (macOS) y montaje con ffmpeg.

```sh
brew install ffmpeg && pip3 install pillow
tools/video/build.sh
```

Edita la narración en [`tools/video/narr.py`](../tools/video/narr.py) y las diapositivas en [`tools/video/slides.py`](../tools/video/slides.py).
