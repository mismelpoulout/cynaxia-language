"""API para anfitriones Python: cargar módulos `.cyn` verificados e invocar sus funciones.

Cada llamada usa un intérprete nuevo, de modo que no hay estado compartido entre peticiones
ni entre hilos, y el resultado depende solo de los argumentos.
"""

from __future__ import annotations

import asyncio
import dataclasses
import hashlib
import math
from collections.abc import Callable
from pathlib import Path
from typing import Any

from .checker import Checker
from .errors import CynError
from .interpreter import Interpreter, Limits
from .lexer import INT_MAX, INT_MIN
from .parser import parse
from .values import CDict

MAX_DEPTH = 32
# Presupuesto por defecto para reglas de negocio: mucho más estricto que el de un juego.
POLICY_LIMITS = Limits(max_steps=200_000, max_call_depth=64, max_seconds=0.25,
                       max_array=10_000, max_string=200_000)


def to_cyn(value: Any, _depth: int = 0) -> Any:
    """Convierte datos de Python (o un modelo Pydantic / dataclass) en valores CYN."""
    if _depth > MAX_DEPTH:
        raise TypeError("Valor demasiado anidado para CYN")
    if value is None or type(value) in (bool, str, float):
        return value
    if isinstance(value, int) and not isinstance(value, bool):
        if not INT_MIN <= value <= INT_MAX:
            raise OverflowError("Entero fuera del rango de CYN")
        return int(value)
    if isinstance(value, str):
        return str.__str__(value)
    if isinstance(value, (list, tuple)):
        return [to_cyn(x, _depth + 1) for x in value]
    if isinstance(value, dict):
        out = CDict()
        for key, item in value.items():
            if not isinstance(key, (str, int, bool)):
                raise TypeError("Las claves deben ser str, int o bool")
            out.set(to_cyn(key, _depth + 1), to_cyn(item, _depth + 1))
        return out
    if hasattr(value, "model_dump"):
        return to_cyn(value.model_dump(mode="json"), _depth)
    if dataclasses.is_dataclass(value) and not isinstance(value, type):
        return to_cyn(dataclasses.asdict(value), _depth)
    raise TypeError(f"Tipo no permitido en CYN: {type(value).__name__}")


def from_cyn(value: Any, _depth: int = 0) -> Any:
    """Convierte un valor CYN en datos de Python. Funciones, clases y objetos no salen del script."""
    if _depth > MAX_DEPTH:
        raise TypeError("Valor demasiado anidado")
    if value is None or type(value) in (bool, int, float, str):
        return value
    if type(value) is list:
        return [from_cyn(x, _depth + 1) for x in value]
    if type(value) is CDict:
        return {k: from_cyn(v, _depth + 1) for k, v in value.data.values()}
    raise TypeError("El resultado no es un dato serializable")


class CynModule:
    """Módulo `.cyn` analizado y comprobado, listo para invocarse."""

    def __init__(self, source: str, name: str = "<input>", *, natives: dict[str, Callable] | None = None,
                 limits: Limits = POLICY_LIMITS) -> None:
        self.name, self.limits = name, limits
        self.natives = dict(natives or {})
        self.sha256 = hashlib.sha256(source.encode("utf-8")).hexdigest()
        self.program = parse(source, name)
        for diagnostic in Checker(set(self.natives)).check(self.program):
            if diagnostic.severity == "error":
                raise diagnostic

    @classmethod
    def load(cls, path: str | Path, *, sha256: str | None = None, **kwargs: Any) -> CynModule:
        """Carga un archivo local. Con `sha256`, rechaza un contenido distinto del esperado."""
        path = Path(path)
        data = path.read_bytes()
        if sha256 is not None and hashlib.sha256(data).hexdigest() != sha256:
            raise CynError("R060", "La integridad del módulo no coincide", path.name)
        return cls(data.decode("utf-8"), path.name, **kwargs)

    def _interpreter(self, output: Callable[[str], None]) -> Interpreter:
        interpreter = Interpreter(output=output, limits=self.limits)
        for name, fn in self.natives.items():
            interpreter.define_native(name, _wrap_native(name, fn))
        return interpreter

    def call(self, function: str, *args: Any, output: Callable[[str], None] = lambda _: None) -> Any:
        interpreter = self._interpreter(output)
        values = [to_cyn(a) for a in args]
        interpreter.run(self.program)
        result = interpreter.invoke(function, values)
        try:
            return from_cyn(result)
        except TypeError as error:
            raise CynError("R030", str(error), self.name) from None

    async def acall(self, function: str, *args: Any) -> Any:
        """Ejecuta fuera del bucle de eventos (para FastAPI y otros anfitriones asíncronos)."""
        return await asyncio.to_thread(self.call, function, *args)


def _wrap_native(name: str, fn: Callable) -> Callable:
    def native(interpreter: Interpreter, args: list) -> Any:
        try:
            result = fn(*[from_cyn(a) for a in args])
            if isinstance(result, float) and not math.isfinite(result):
                raise ValueError("resultado no finito")
            return to_cyn(result)
        except CynError:
            raise
        except Exception as error:  # el detalle del anfitrión no se expone al script
            raise CynError("R100", f"{name}: argumentos inválidos", interpreter.file) from error

    return native


__all__ = ["CynModule", "POLICY_LIMITS", "to_cyn", "from_cyn"]
