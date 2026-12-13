# Errores en vivo

La extensión usa la herramienta `cyn` del motor para analizar tu script (incluyendo otros archivos del proyecto).

```sh
swift build -c release --product cyn
cp .build/release/cyn /usr/local/bin/
```

Sin `cyn` sólo se comprueban llaves y cadenas ("CYN básico" en la barra de estado). Si está en otra ruta, ejecuta **CYN: Indicar ruta de la herramienta cyn**.
