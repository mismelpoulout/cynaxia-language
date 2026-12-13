# Qué es CYN

CYN es el lenguaje de scripting de **Cynaxia Engine**. Cada entidad del juego puede tener un script `.cyn`:

```cyn
class Player {
    var speed = 120

    func onReady() {
        print("Hola, mundo")
    }

    func onUpdate(dt) {
        if Input.pressed("jump") { self.jump() }
    }
}
```

Los archivos `.cyn` se reconocen automáticamente. Usa los *snippets* (`class`, `onUpdate`, `if`…) para escribir más rápido.
