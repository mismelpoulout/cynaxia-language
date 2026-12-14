# CYN para Kotlin y Android

`com.cynaxia.cyn:runtime-android`: biblioteca Kotlin/JVM sin dependencias. Guía completa: [CYN en Kotlin y Python](../docs/kotlin-y-python.md).

```sh
cd kotlin
./gradlew test                 # suite de conformidad y API de anfitrión (necesita JDK 17+)
./gradlew installDist
../conformance/run.sh build/install/runtime-android/bin/runtime-android
```

Se ha probado en JVM de escritorio. Las pruebas instrumentadas en un dispositivo Android están pendientes.
